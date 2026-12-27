import { MatrixError, type MatrixClient } from 'matrix-js-sdk';
import { describe, expect, it, vi } from 'vitest';
import lockfile from '../../../package-lock.json?raw';
import { createAttachmentSend, decryptAttachment, MAX_ATTACHMENT_BYTES, mediaSource, type EncryptedFile as ReceivedFile } from '../attachments';

const ROOM = '!room:example.org';
const SECRET = 'the contents of a private file';

interface FakeOptions {
  encrypted?: boolean;
  cryptoSaysEncrypted?: boolean;
  crypto?: boolean;
  known?: boolean;
  serverLimit?: number;
}

function fakeClient(options: FakeOptions = {}) {
  const state = { encrypted: options.encrypted ?? true };
  const unsent = new Map<string, object>();
  const room = {
    hasEncryptionStateEvent: () => state.encrypted,
    findEventById: (id: string) => unsent.get(id),
  };
  const crypto = { isEncryptionEnabledInRoom: vi.fn(async () => options.cryptoSaysEncrypted ?? false) };
  const uploadContent = vi.fn(async (_body: Blob, _options: Record<string, unknown>) => ({ content_uri: 'mxc://example.org/file' }));
  const sendEvent = vi.fn(async (_room: string, _type: string, _content: Record<string, unknown>, _txnId: string) => ({ event_id: '$sent' }));
  const resendEvent = vi.fn(async () => ({ event_id: '$sent' }));
  const cancelPendingEvent = vi.fn();
  const client = {
    getRoom: () => (options.known === false ? null : room),
    getCrypto: () => (options.crypto === false ? undefined : crypto),
    getMediaConfig: async () => ({ 'm.upload.size': options.serverLimit }),
    makeTxnId: () => 'txn1',
    uploadContent,
    sendEvent,
    resendEvent,
    cancelPendingEvent,
  } as unknown as MatrixClient;
  return { client, state, unsent, crypto, uploadContent, sendEvent, resendEvent, cancelPendingEvent };
}

const secretFile = () => new File([SECRET], 'passport.pdf', { type: 'application/pdf' });

const readBytes = (blob: Blob) =>
  new Promise<Uint8Array>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(new Uint8Array(reader.result as ArrayBuffer));
    reader.onerror = () => reject(reader.error);
    reader.readAsArrayBuffer(blob);
  });

const base64 = (value: string) =>
  Uint8Array.from(atob(value.replace(/-/g, '+').replace(/_/g, '/')), (char) => char.charCodeAt(0));
const text = (bytes: Uint8Array) => new TextDecoder('latin1').decode(bytes);

interface EncryptedFile {
  url: string;
  v: string;
  key: { k: string; alg: string };
  iv: string;
  hashes: { sha256: string };
}

describe('sending to an encrypted room', () => {
  it('uploads only ciphertext, without the name or type', async () => {
    const fake = fakeClient();
    await createAttachmentSend(fake.client, ROOM, secretFile()).send();

    const [body, options] = fake.uploadContent.mock.calls[0]!;
    expect(text(await readBytes(body))).not.toContain(SECRET);
    expect(body.type).toBe('application/octet-stream');
    expect(options).toEqual({ type: 'application/octet-stream', includeFilename: false });
    expect(body).not.toBeInstanceOf(File);
  });

  it('puts what another client needs to decrypt it in the message, and no plain url', async () => {
    const fake = fakeClient();
    await createAttachmentSend(fake.client, ROOM, secretFile()).send();

    const content = fake.sendEvent.mock.calls[0]![2];
    expect(content).toMatchObject({
      msgtype: 'm.file',
      body: 'passport.pdf',
      filename: 'passport.pdf',
      info: { mimetype: 'application/pdf', size: SECRET.length },
      file: { url: 'mxc://example.org/file', v: 'v2', key: { alg: 'A256CTR' } },
    });
    expect(content).not.toHaveProperty('url');

    // Decrypted by an independent implementation, as another client would.
    const file = content.file as EncryptedFile;
    const ciphertext = await readBytes(fake.uploadContent.mock.calls[0]![0]);
    const digest = await crypto.subtle.digest('SHA-256', ciphertext as Uint8Array<ArrayBuffer>);
    expect(new Uint8Array(digest)).toEqual(base64(file.hashes.sha256));
    const key = await crypto.subtle.importKey('raw', base64(file.key.k), 'AES-CTR', false, ['decrypt']);
    const plain = await crypto.subtle.decrypt(
      { name: 'AES-CTR', counter: base64(file.iv), length: 64 },
      key,
      ciphertext as Uint8Array<ArrayBuffer>,
    );
    expect(text(new Uint8Array(plain))).toBe(SECRET);
  });

  it('encrypts when only the crypto store knows the room is encrypted', async () => {
    const fake = fakeClient({ encrypted: false, cryptoSaysEncrypted: true });
    await createAttachmentSend(fake.client, ROOM, secretFile()).send();
    expect(fake.sendEvent.mock.calls[0]![2]).toHaveProperty('file');
  });
});

describe('when Halo cannot be sure', () => {
  it('uploads nothing while encryption is not ready', async () => {
    const fake = fakeClient({ crypto: false });
    await expect(createAttachmentSend(fake.client, ROOM, secretFile()).send()).rejects.toMatchObject({ code: 'cryptoNotReady' });
    expect(fake.uploadContent).not.toHaveBeenCalled();
  });

  it('uploads nothing to an unknown room', async () => {
    const fake = fakeClient({ known: false });
    await expect(createAttachmentSend(fake.client, ROOM, secretFile()).send()).rejects.toMatchObject({ code: 'roomUnknown' });
    expect(fake.uploadContent).not.toHaveBeenCalled();
  });

  it('uploads nothing when the encryption check fails', async () => {
    const fake = fakeClient({ encrypted: false });
    fake.crypto.isEncryptionEnabledInRoom.mockRejectedValue(new Error('store closed'));
    await expect(createAttachmentSend(fake.client, ROOM, secretFile()).send()).rejects.toThrow('store closed');
    expect(fake.uploadContent).not.toHaveBeenCalled();
  });

  it('shares no address when encryption is turned on during the upload, and encrypts on retry', async () => {
    const fake = fakeClient({ encrypted: false });
    fake.uploadContent.mockImplementationOnce(async () => {
      fake.state.encrypted = true;
      return { content_uri: 'mxc://example.org/readable' };
    });
    const send = createAttachmentSend(fake.client, ROOM, secretFile());
    await expect(send.send()).rejects.toMatchObject({ code: 'encryptionChanged' });
    expect(fake.sendEvent).not.toHaveBeenCalled();

    await send.send();
    const content = fake.sendEvent.mock.calls[0]![2];
    expect(content).toHaveProperty('file');
    expect(JSON.stringify(content)).not.toContain('readable');
  });
});

describe('sending to an unencrypted room', () => {
  it('uploads the file as it is', async () => {
    const fake = fakeClient({ encrypted: false });
    const file = new File(['pixels'], 'cat.png', { type: 'image/png' });
    await createAttachmentSend(fake.client, ROOM, file).send();
    expect(fake.uploadContent).toHaveBeenCalledWith(file, { name: 'cat.png', type: 'image/png' });
    const content = fake.sendEvent.mock.calls[0]![2];
    expect(content).toMatchObject({ msgtype: 'm.image', url: 'mxc://example.org/file' });
    expect(content).not.toHaveProperty('file');
  });
});

describe('limits and retry', () => {
  it('refuses a file over the server limit before uploading', async () => {
    const fake = fakeClient({ serverLimit: 10 });
    await expect(createAttachmentSend(fake.client, ROOM, secretFile()).send()).rejects.toMatchObject({ code: 'tooLarge', limitBytes: 10 });
    expect(fake.uploadContent).not.toHaveBeenCalled();
  });

  it("keeps Halo's own limit when the server allows more", async () => {
    const fake = fakeClient({ serverLimit: MAX_ATTACHMENT_BYTES * 2 });
    const file = secretFile();
    Object.defineProperty(file, 'size', { value: MAX_ATTACHMENT_BYTES + 1 });
    await expect(createAttachmentSend(fake.client, ROOM, file).send()).rejects.toMatchObject({ limitBytes: MAX_ATTACHMENT_BYTES });
  });

  it('reports a refusal by the server as too large', async () => {
    const fake = fakeClient();
    fake.uploadContent.mockRejectedValue(new MatrixError({ errcode: 'M_TOO_LARGE' }, 413));
    await expect(createAttachmentSend(fake.client, ROOM, secretFile()).send()).rejects.toMatchObject({ code: 'tooLarge' });
  });

  it('resends the unsent message instead of uploading or sending again', async () => {
    const fake = fakeClient();
    const unsent = {};
    fake.sendEvent.mockImplementationOnce(async () => {
      fake.unsent.set(`~${ROOM}:txn1`, unsent);
      throw new Error('offline');
    });
    const send = createAttachmentSend(fake.client, ROOM, secretFile());
    await expect(send.send()).rejects.toThrow('offline');
    await send.send();
    expect(fake.uploadContent).toHaveBeenCalledTimes(1);
    expect(fake.sendEvent).toHaveBeenCalledTimes(1);
    expect(fake.resendEvent).toHaveBeenCalledWith(unsent, expect.anything());

    send.discard();
    expect(fake.cancelPendingEvent).toHaveBeenCalledWith(unsent);
  });
});

describe('receiving', () => {
  // Made with OpenSSL (`openssl enc -aes-256-ctr`), not with the engine under test.
  const ciphertext = base64('mUcFrhtg3QRmmrfuRTdIo2Z9AM5Y/g==');
  const file = (): ReceivedFile => ({
    url: 'mxc://example.org/abc',
    v: 'v2',
    key: { kty: 'oct', key_ops: ['encrypt', 'decrypt'], alg: 'A256CTR', k: 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8', ext: true },
    iv: 'Dw4NDAsKCQgAAAAAAAAAAA',
    hashes: { sha256: 'u9gNKMftid3NxNl8Yc5XUfvTZVuG2adFq9dAInSfllk' },
  });

  it('decrypts a file another implementation encrypted', async () => {
    expect(text(await decryptAttachment(ciphertext, file()))).toBe('halo attachment vector');
  });

  it('rejects a changed byte', async () => {
    const changed = ciphertext.slice();
    changed[3]! ^= 1;
    await expect(decryptAttachment(changed, file())).rejects.toBeDefined();
  });

  it('decrypts what Halo sends', async () => {
    const fake = fakeClient();
    await createAttachmentSend(fake.client, ROOM, secretFile()).send();
    const media = mediaSource(fake.sendEvent.mock.calls[0]![2]);
    if (media?.kind !== 'encrypted') throw new Error('expected an encrypted file');
    expect(text(await decryptAttachment(await readBytes(fake.uploadContent.mock.calls[0]![0]), media.file))).toBe(SECRET);
  });

  it('accepts a complete encrypted file, and a plain url', () => {
    expect(mediaSource({ file: file() })).toEqual({ kind: 'encrypted', file: file() });
    expect(mediaSource({ url: 'mxc://example.org/abc' })).toEqual({ kind: 'plain', url: 'mxc://example.org/abc' });
    expect(mediaSource({ body: 'text' })).toBeUndefined();
    expect(mediaSource({ url: 'https://example.org/track.png' })).toBeUndefined();
  });

  it.each<[string, unknown]>([
    ['null', null],
    ['a string', 'mxc://example.org/abc'],
    ['no hash', { ...file(), hashes: {} }],
    ['a short hash', { ...file(), hashes: { sha256: 'abc' } }],
    ['version 1', { ...file(), v: 'v1' }],
    ['another algorithm', { ...file(), key: { ...file().key, alg: 'A128CTR' } }],
    ['no key', { ...file(), key: undefined }],
    ['a short IV', { ...file(), iv: 'AAAA' }],
    ['a web address', { ...file(), url: 'https://example.org/abc' }],
    ['a path in the address', { ...file(), url: 'mxc://example.org/../abc' }],
  ])('treats a file with %s as invalid, never falling back to url', (_name, broken) => {
    expect(mediaSource({ file: broken, url: 'mxc://example.org/decoy' })).toEqual({ kind: 'invalid' });
  });
});

it('installs one crypto engine: a second copy would be a separate, uninitialised module', () => {
  const lock = JSON.parse(lockfile) as { packages: Record<string, unknown> };
  const copies = Object.keys(lock.packages).filter((path) => path.endsWith('@matrix-org/matrix-sdk-crypto-wasm'));
  expect(copies).toEqual(['node_modules/@matrix-org/matrix-sdk-crypto-wasm']);
});

describe('media captions', () => {
  it('sets body to trimmed caption while preserving filename in encrypted and plain rooms', async () => {
    const encrypted = fakeClient({ encrypted: true });
    await createAttachmentSend(encrypted.client, ROOM, secretFile(), '  My caption  ').send();
    expect(encrypted.sendEvent.mock.calls[0]![2]).toMatchObject({
      body: 'My caption',
      filename: 'passport.pdf',
      file: { url: 'mxc://example.org/file' },
    });

    const plain = fakeClient({ encrypted: false });
    await createAttachmentSend(plain.client, ROOM, secretFile(), 'Plain caption').send();
    expect(plain.sendEvent.mock.calls[0]![2]).toMatchObject({
      body: 'Plain caption',
      filename: 'passport.pdf',
      url: 'mxc://example.org/file',
    });
  });

  it('falls back to filename when caption is empty or whitespace', async () => {
    const fake = fakeClient({ encrypted: false });
    await createAttachmentSend(fake.client, ROOM, secretFile(), '   ').send();
    expect(fake.sendEvent.mock.calls[0]![2]).toMatchObject({
      body: 'passport.pdf',
      filename: 'passport.pdf',
    });
  });
});
