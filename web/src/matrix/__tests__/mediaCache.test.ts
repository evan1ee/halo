import { beforeEach, describe, expect, it, vi } from 'vitest';
import { MAX_ATTACHMENT_BYTES, type MediaSource } from '../attachments';
import { MediaCache, safeMediaType } from '../mediaCache';

const plain = (id: string): MediaSource => ({ kind: 'plain', url: `mxc://example.org/${id}` });
const served = (body: string, headers: Record<string, string> = {}) => new Response(body, { headers });

let blobs: Map<string, Blob>;
let revoked: string[];

beforeEach(() => {
  blobs = new Map();
  revoked = [];
  // jsdom has no blob URLs.
  URL.createObjectURL = (blob) => {
    const url = `blob:${blobs.size + 1}`;
    blobs.set(url, blob as Blob);
    return url;
  };
  URL.revokeObjectURL = (url) => void revoked.push(url);
});

describe('safeMediaType', () => {
  it.each([
    ['image/png', 'image/png'],
    ['IMAGE/JPEG; q=1', 'image/jpeg'],
    ['image/jpg', 'image/jpeg'],
    ['video/mp4', 'video/mp4'],
    ['text/html', 'application/octet-stream'],
    ['image/svg+xml', 'application/octet-stream'],
    ['application/xhtml+xml', 'application/octet-stream'],
    ['text/xml', 'application/octet-stream'],
    ['application/pdf', 'application/octet-stream'],
    ['', 'application/octet-stream'],
    [undefined, 'application/octet-stream'],
  ])('%s becomes %s', (stated, expected) => expect(safeMediaType(stated)).toBe(expected));
});

describe('MediaCache', () => {
  it('never gives a blob a type that can run script, whoever states it', async () => {
    const cache = new MediaCache(async () => served('<script>', { 'Content-Type': 'text/html' }));
    const byServer = await cache.open({ source: plain('a') });
    const bySender = await cache.open({ source: plain('b'), mimetype: 'image/svg+xml' });
    expect(blobs.get(byServer.url)!.type).toBe('application/octet-stream');
    expect(blobs.get(bySender.url)!.type).toBe('application/octet-stream');
  });

  it('downloads a file once', async () => {
    const download = vi.fn(async () => served('x'));
    const cache = new MediaCache(download);
    const [first, second] = await Promise.all([cache.open({ source: plain('a') }), cache.open({ source: plain('a') })]);
    expect((await cache.open({ source: plain('a') })).url).toBe(first.url);
    expect(second.url).toBe(first.url);
    expect(download).toHaveBeenCalledTimes(1);
  });

  it('has a file at hand once it was opened, until it is cleared', async () => {
    const cache = new MediaCache(async () => served('x'));
    expect(cache.peek({ source: plain('a') })).toBeNull();
    const opened = await cache.open({ source: plain('a') });
    expect(cache.peek({ source: plain('a') })?.url).toBe(opened.url);
    expect(cache.peek({ source: plain('b') })).toBeNull();
    cache.clear();
    expect(cache.peek({ source: plain('a') })).toBeNull();
  });

  it("does not give an event with another key the file's decrypted copy", async () => {
    const encrypted = (k: string): MediaSource => ({
      kind: 'encrypted',
      file: {
        url: 'mxc://example.org/abc',
        v: 'v2',
        key: { kty: 'oct', key_ops: ['encrypt', 'decrypt'], alg: 'A256CTR', k, ext: true },
        iv: 'Dw4NDAsKCQgAAAAAAAAAAA',
        hashes: { sha256: 'u9gNKMftid3NxNl8Yc5XUfvTZVuG2adFq9dAInSfllk' },
      },
    });
    const ciphertext = Uint8Array.from(atob('mUcFrhtg3QRmmrfuRTdIo2Z9AM5Y/g=='), (char) => char.charCodeAt(0));
    const download = vi.fn(async () => new Response(ciphertext));
    const cache = new MediaCache(download);
    const right = await cache.open({ source: encrypted('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8') });
    const wrong = await cache.open({ source: encrypted('BAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8') });
    expect(wrong.url).not.toBe(right.url);
    expect(download).toHaveBeenCalledTimes(2);
  });

  it('reports ciphertext that fails its hash as undecryptable', async () => {
    const source: MediaSource = {
      kind: 'encrypted',
      file: {
        url: 'mxc://example.org/abc',
        v: 'v2',
        key: { kty: 'oct', key_ops: ['encrypt', 'decrypt'], alg: 'A256CTR', k: 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8', ext: true },
        iv: 'Dw4NDAsKCQgAAAAAAAAAAA',
        hashes: { sha256: 'u9gNKMftid3NxNl8Yc5XUfvTZVuG2adFq9dAInSfllk' },
      },
    };
    await expect(new MediaCache(async () => served('tampered')).open({ source })).rejects.toMatchObject({ code: 'undecryptable' });
    expect(blobs.size).toBe(0);
  });

  it('downloads nothing for an invalid file', async () => {
    const download = vi.fn(async () => served('x'));
    await expect(new MediaCache(download).open({ source: { kind: 'invalid' } })).rejects.toMatchObject({ code: 'undecryptable' });
    expect(download).not.toHaveBeenCalled();
  });

  it('reports a failed download, and tries again when asked', async () => {
    const download = vi.fn(async () => served('x')).mockRejectedValueOnce(new Error('offline')).mockResolvedValueOnce(new Response('', { status: 404 }));
    const cache = new MediaCache(download);
    await expect(cache.open({ source: plain('a') })).rejects.toMatchObject({ code: 'unavailable' });
    await expect(cache.open({ source: plain('a') })).rejects.toMatchObject({ code: 'unavailable' });
    await expect(cache.open({ source: plain('a') })).resolves.toBeDefined();
  });

  it('asks before loading a large file, by its stated size, its header or what arrives', async () => {
    const large = { 'Content-Length': String(MAX_ATTACHMENT_BYTES + 1) };
    const download = vi.fn(async () => served('x', large));
    const cache = new MediaCache(download);
    await expect(cache.open({ source: plain('a'), size: MAX_ATTACHMENT_BYTES + 1 })).rejects.toMatchObject({ code: 'needsConfirmation' });
    expect(download).not.toHaveBeenCalled();
    await expect(cache.open({ source: plain('a'), size: 1 })).rejects.toMatchObject({ code: 'needsConfirmation' });

    const megabyte = new Uint8Array(1024 * 1024);
    const pulled = vi.fn((controller: ReadableStreamDefaultController) => controller.enqueue(megabyte));
    const endless = new MediaCache(async () => new Response(new ReadableStream({ pull: pulled })));
    await expect(endless.open({ source: plain('a') })).rejects.toMatchObject({ code: 'needsConfirmation' });
    expect(pulled.mock.calls.length).toBeLessThan(55);

    await expect(cache.open({ source: plain('a'), size: MAX_ATTACHMENT_BYTES + 1, allowLarge: true })).resolves.toBeDefined();
  });

  it('drops the least recently used file over the limit, but never one on screen', async () => {
    const cache = new MediaCache(async () => served('12345'), 10);
    const onScreen = await cache.open({ source: plain('a') });
    const b = await cache.open({ source: plain('b') });
    b.release();
    const c = await cache.open({ source: plain('c') });
    c.release();
    expect(revoked).toEqual([b.url]);
    await cache.open({ source: plain('d') });
    expect(revoked).toEqual([b.url, c.url]);
    expect(revoked).not.toContain(onScreen.url);
  });

  it('forgets everything on sign-out and discards a download that finishes later', async () => {
    let finish = (_: Response) => {};
    let signal: AbortSignal | undefined;
    const cache = new MediaCache((url, s) => {
      if (url.endsWith('/a')) return Promise.resolve(served('x'));
      signal = s;
      return new Promise((resolve) => { finish = resolve; });
    });
    const opened = await cache.open({ source: plain('a') });
    const late = cache.open({ source: plain('late') });
    cache.clear();
    expect(revoked).toEqual([opened.url]);
    expect(signal!.aborted).toBe(true);
    finish(served('private'));
    await expect(late).rejects.toMatchObject({ code: 'unavailable' });
    expect(blobs.size).toBe(1);
  });
});
