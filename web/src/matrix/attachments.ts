import { Attachment, initAsync } from '@matrix-org/matrix-sdk-crypto-wasm';
import { MatrixError, type MatrixClient } from 'matrix-js-sdk';

/** The same limit as iOS (`OutgoingFile.maximumBytes`); the homeserver's own limit applies when it is lower. */
export const MAX_ATTACHMENT_BYTES = 50 * 1024 * 1024;

const OPAQUE_TYPE = 'application/octet-stream';

export type AttachmentErrorCode = 'tooLarge' | 'cryptoNotReady' | 'roomUnknown' | 'encryptionChanged';

export class AttachmentError extends Error {
  readonly code: AttachmentErrorCode;
  readonly limitBytes?: number;

  constructor(code: AttachmentErrorCode, limitBytes?: number) {
    super(code);
    this.name = 'AttachmentError';
    this.code = code;
    this.limitBytes = limitBytes;
  }
}

/** One attachment on its way to a room. `send` may be called again after a failure: it continues where it stopped. */
export interface AttachmentSend {
  send(): Promise<void>;
  /** Forgets an attachment that failed, with its unsent message in the timeline. */
  discard(): void;
}

interface PreparedMessage {
  encrypted: boolean;
  content: Record<string, unknown>;
}

function messageType(mimetype: string): string {
  if (mimetype.startsWith('image/')) return 'm.image';
  if (mimetype.startsWith('video/')) return 'm.video';
  if (mimetype.startsWith('audio/')) return 'm.audio';
  return 'm.file';
}

/**
 * Whether the room is encrypted, by the rule matrix-js-sdk applies to events: the room state or the crypto store says so.
 * A room this client doesn't know is an error, never "not encrypted".
 */
async function isEncryptedRoom(client: MatrixClient, roomId: string): Promise<boolean> {
  const room = client.getRoom(roomId);
  if (!room) throw new AttachmentError('roomUnknown');
  if (room.hasEncryptionStateEvent()) return true;
  return (await client.getCrypto()?.isEncryptionEnabledInRoom(roomId)) ?? false;
}

async function uploadLimit(client: MatrixClient): Promise<number> {
  try {
    const serverLimit = (await client.getMediaConfig(true))['m.upload.size'];
    if (typeof serverLimit === 'number' && serverLimit > 0) return Math.min(serverLimit, MAX_ATTACHMENT_BYTES);
  } catch {
    // The limit is only a courtesy check: the server refuses what it doesn't accept.
  }
  return MAX_ATTACHMENT_BYTES;
}

async function encryptFile(file: File): Promise<{ ciphertext: Blob; info: Record<string, unknown> }> {
  await initAsync();
  const encrypted = Attachment.encrypt(new Uint8Array(await file.arrayBuffer()));
  try {
    const info = encrypted.mediaEncryptionInfo;
    if (!info) throw new Error('Attachment encryption returned no key.');
    return {
      ciphertext: new Blob([encrypted.encryptedData as Uint8Array<ArrayBuffer>], { type: OPAQUE_TYPE }),
      info: JSON.parse(info) as Record<string, unknown>,
    };
  } finally {
    encrypted.free();
  }
}

async function upload(client: MatrixClient, body: Blob, options: Parameters<MatrixClient['uploadContent']>[1]): Promise<string> {
  try {
    return (await client.uploadContent(body, options)).content_uri;
  } catch (err) {
    if (err instanceof MatrixError && err.httpStatus === 413) throw new AttachmentError('tooLarge');
    throw err;
  }
}

async function prepare(client: MatrixClient, roomId: string, file: File): Promise<PreparedMessage> {
  const encrypted = await isEncryptedRoom(client, roomId);
  // Before anything leaves the device: without crypto the message couldn't be sent, but the file would already be uploaded.
  if (encrypted && !client.getCrypto()) throw new AttachmentError('cryptoNotReady');

  const limit = await uploadLimit(client);
  if (file.size > limit) throw new AttachmentError('tooLarge', limit);

  const mimetype = file.type || OPAQUE_TYPE;
  const message = {
    msgtype: messageType(mimetype),
    body: file.name,
    filename: file.name,
    info: { mimetype, size: file.size },
  };

  if (!encrypted) {
    const url = await upload(client, file, { name: file.name, type: mimetype });
    return { encrypted, content: { ...message, url } };
  }
  const { ciphertext, info } = await encryptFile(file);
  // The name and type of the file are as private as its content: the server gets neither.
  const url = await upload(client, ciphertext, { type: OPAQUE_TYPE, includeFilename: false });
  return { encrypted, content: { ...message, file: { ...info, url } } };
}

/**
 * Sends `file` to `roomId`, encrypted on this device when the room is encrypted. Nothing falls back to an unencrypted upload.
 * Design: docs/security/WEB_ENCRYPTED_ATTACHMENTS.md.
 */
export function createAttachmentSend(client: MatrixClient, roomId: string, file: File): AttachmentSend {
  let prepared: PreparedMessage | null = null;
  // One transaction ID for every attempt, so a message the server did receive isn't sent twice.
  const txnId = client.makeTxnId();
  const unsentMessage = () => client.getRoom(roomId)?.findEventById(`~${roomId}:${txnId}`);

  return {
    async send() {
      prepared ??= await prepare(client, roomId, file);
      // Encryption may have been turned on during the upload. Sharing the address of a readable file, or a key in a readable
      // message, would defeat it; the next attempt prepares the file again.
      if ((await isEncryptedRoom(client, roomId)) !== prepared.encrypted) {
        prepared = null;
        this.discard();
        throw new AttachmentError('encryptionChanged');
      }
      const room = client.getRoom(roomId);
      const unsent = unsentMessage();
      if (room && unsent) {
        await client.resendEvent(unsent, room);
      } else {
        await client.sendEvent(roomId, 'm.room.message' as never, prepared.content as never, txnId);
      }
    },
    discard() {
      const unsent = unsentMessage();
      if (unsent) client.cancelPendingEvent(unsent);
    },
  };
}
