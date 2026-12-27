import { Attachment, EncryptedAttachment, initAsync } from '@matrix-org/matrix-sdk-crypto-wasm';
import { MatrixError, type MatrixClient } from 'matrix-js-sdk';

/** The same limit as iOS (`OutgoingFile.maximumBytes`); the homeserver's own limit applies when it is lower. */
export const MAX_ATTACHMENT_BYTES = 50 * 1024 * 1024;

/** For content whose type is private or unsafe to act on. */
export const OPAQUE_TYPE = 'application/octet-stream';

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

async function prepare(client: MatrixClient, roomId: string, file: File, caption?: string): Promise<PreparedMessage> {
  const encrypted = await isEncryptedRoom(client, roomId);
  // Before anything leaves the device: without crypto the message couldn't be sent, but the file would already be uploaded.
  if (encrypted && !client.getCrypto()) throw new AttachmentError('cryptoNotReady');

  const limit = await uploadLimit(client);
  if (file.size > limit) throw new AttachmentError('tooLarge', limit);

  const mimetype = file.type || OPAQUE_TYPE;
  const trimmedCaption = caption?.trim();
  const message = {
    msgtype: messageType(mimetype),
    body: trimmedCaption || file.name,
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
export function createAttachmentSend(client: MatrixClient, roomId: string, file: File, caption?: string): AttachmentSend {
  let prepared: PreparedMessage | null = null;
  // One transaction ID for every attempt, so a message the server did receive isn't sent twice.
  const txnId = client.makeTxnId();
  const unsentMessage = () => client.getRoom(roomId)?.findEventById(`~${roomId}:${txnId}`);

  return {
    async send() {
      prepared ??= await prepare(client, roomId, file, caption);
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

/** The `file` of an encrypted attachment: where the ciphertext is, and what decrypts and verifies it. */
export interface EncryptedFile {
  url: string;
  v: 'v2';
  key: Record<string, unknown> & { alg: 'A256CTR'; k: string };
  iv: string;
  hashes: { sha256: string };
}

export type MediaSource = { kind: 'plain'; url: string } | { kind: 'encrypted'; file: EncryptedFile } | { kind: 'invalid' };

const MXC_URL = /^mxc:\/\/[^/?#\s]+\/[A-Za-z0-9_-]+$/;
const KEY_256_BIT = /^[A-Za-z0-9_-]{43}=?$/;
const IV_128_BIT = /^[A-Za-z0-9+/]{22}(==)?$/;
const SHA_256 = /^[A-Za-z0-9+/]{43}=?$/;

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);
const matches = (pattern: RegExp, value: unknown): value is string => typeof value === 'string' && pattern.test(value);

function parseEncryptedFile(value: unknown): EncryptedFile | null {
  if (!isRecord(value) || !isRecord(value.key) || !isRecord(value.hashes)) return null;
  const { url, v, key, iv, hashes } = value;
  if (!matches(MXC_URL, url) || v !== 'v2' || key.alg !== 'A256CTR') return null;
  if (!matches(KEY_256_BIT, key.k) || !matches(IV_128_BIT, iv) || !matches(SHA_256, hashes.sha256)) return null;
  return { url, v, key: { ...key, alg: key.alg, k: key.k }, iv, hashes: { sha256: hashes.sha256 } };
}

/**
 * Where a message's attachment is, from content another person wrote. A malformed `file` is invalid: it never falls back to
 * `url`, which would show an unverified file in its place.
 */
export function mediaSource(content: Record<string, unknown>): MediaSource | undefined {
  if (content.file !== undefined) {
    const file = parseEncryptedFile(content.file);
    return file ? { kind: 'encrypted', file } : { kind: 'invalid' };
  }
  return matches(MXC_URL, content.url) ? { kind: 'plain', url: content.url } : undefined;
}

/** Checks the hash of `ciphertext` and decrypts it; throws if either fails. */
export async function decryptAttachment(ciphertext: Uint8Array, file: EncryptedFile): Promise<Uint8Array<ArrayBuffer>> {
  await initAsync();
  const { v, key, iv, hashes } = file;
  const attachment = new EncryptedAttachment(ciphertext, JSON.stringify({ v, key, iv, hashes }));
  try {
    return Attachment.decrypt(attachment) as Uint8Array<ArrayBuffer>;
  } finally {
    attachment.free();
  }
}
