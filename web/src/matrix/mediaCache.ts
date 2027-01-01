import { decryptAttachment, MAX_ATTACHMENT_BYTES, OPAQUE_TYPE, type MediaSource } from './attachments';

const MAX_CACHED_BYTES = 100 * 1024 * 1024;

/**
 * Types a browser may show from a blob URL. Those URLs share Halo's origin, which holds the access token, and the sender picks
 * the type: anything that can run script (HTML, SVG, XML, PDF) must stay a download.
 */
const SHOWABLE_TYPES = new Set([
  'image/jpeg', 'image/png', 'image/gif', 'image/webp', 'image/avif', 'image/apng',
  'video/mp4', 'video/webm', 'video/ogg', 'video/quicktime',
  'audio/mpeg', 'audio/mp3', 'audio/mp4', 'audio/x-m4a', 'audio/aac', 'audio/ogg', 'audio/webm', 'audio/wav', 'audio/x-wav', 'audio/flac',
]);

export function safeMediaType(stated: string | null | undefined): string {
  const type = (stated ?? '').split(';')[0]!.trim().toLowerCase();
  if (type === 'image/jpg') return 'image/jpeg';
  return SHOWABLE_TYPES.has(type) ? type : OPAQUE_TYPE;
}

export type MediaErrorCode = 'unavailable' | 'undecryptable' | 'needsConfirmation';

export class MediaError extends Error {
  readonly code: MediaErrorCode;

  constructor(code: MediaErrorCode) {
    super(code);
    this.name = 'MediaError';
    this.code = code;
  }
}

export interface MediaRequest {
  source: MediaSource;
  /** What the sender says the file is. */
  mimetype?: string;
  /** What the sender says its size is: only a hint, the received length is checked too. */
  size?: number;
  /** The person asked for a file over the automatic limit. */
  allowLarge?: boolean;
}

/** A file ready to show. Its URL stays valid until `release`. */
export interface OpenMedia {
  url: string;
  type: string;
  release(): void;
}

interface Entry {
  url: string;
  type: string;
  bytes: number;
  users: number;
  /** Just loaded, with its first user about to open it: not evictable yet. */
  pending: boolean;
}

/** Covers the key, IV and hash: an event that reuses another file's address never gets that file's decrypted copy. */
const keyOf = (source: MediaSource, mimetype: string | undefined) => JSON.stringify([source, mimetype ?? null]);

type Download = (mxcUrl: string, signal: AbortSignal) => Promise<Response>;

/** Reads a response, but stops as soon as it is over the limit. */
async function readBody(response: Response, limit: number): Promise<Uint8Array<ArrayBuffer>> {
  if (Number(response.headers.get('Content-Length')) > limit) {
    await response.body?.cancel();
    throw new MediaError('needsConfirmation');
  }
  const reader = response.body?.getReader();
  if (!reader) return new Uint8Array();
  const chunks: Uint8Array[] = [];
  let length = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    length += value.length;
    if (length > limit) {
      await reader.cancel();
      throw new MediaError('needsConfirmation');
    }
    chunks.push(value);
  }
  const bytes = new Uint8Array(length);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.length;
  }
  return bytes;
}

/** Downloaded (and decrypted) files, in memory only, as blob URLs. */
export class MediaCache {
  /** In order of use, least recent first. */
  private readonly entries = new Map<string, Entry>();
  private readonly loading = new Map<string, Promise<Entry>>();
  private session = new AbortController();
  private readonly download: Download;
  private readonly maxBytes: number;

  constructor(download: Download, maxBytes = MAX_CACHED_BYTES) {
    this.download = download;
    this.maxBytes = maxBytes;
  }

  async open(request: MediaRequest): Promise<OpenMedia> {
    const { source, mimetype, size = 0, allowLarge = false } = request;
    if (source.kind === 'invalid') throw new MediaError('undecryptable');

    const key = keyOf(source, mimetype);
    let entry = this.entries.get(key);
    if (!entry) {
      if (size > MAX_ATTACHMENT_BYTES && !allowLarge) throw new MediaError('needsConfirmation');
      const loadKey = `${allowLarge}${key}`;
      let load = this.loading.get(loadKey);
      if (!load) {
        const started = this.load(key, source, mimetype, allowLarge).finally(() => {
          if (this.loading.get(loadKey) === started) this.loading.delete(loadKey);
        });
        load = started;
        this.loading.set(loadKey, load);
      }
      const { signal } = this.session;
      entry = await load;
      if (signal.aborted) throw new MediaError('unavailable');
    }

    const opened = entry;
    opened.users += 1;
    opened.pending = false;
    this.entries.delete(key);
    this.entries.set(key, opened);
    this.evict();
    let released = false;
    return {
      url: opened.url,
      type: opened.type,
      release: () => {
        if (released) return;
        released = true;
        opened.users -= 1;
        this.evict();
      },
    };
  }

  /** A file that is already here, to show in the first frame. `open` it as well: this doesn't keep its URL valid. */
  peek({ source, mimetype }: MediaRequest): Pick<OpenMedia, 'url' | 'type'> | null {
    return this.entries.get(keyOf(source, mimetype)) ?? null;
  }

  /** On sign-out. Downloads still running are stopped, and what they return is discarded. */
  clear(): void {
    this.session.abort();
    this.session = new AbortController();
    this.loading.clear();
    for (const entry of this.entries.values()) URL.revokeObjectURL(entry.url);
    this.entries.clear();
  }

  private async load(
    key: string,
    source: Exclude<MediaSource, { kind: 'invalid' }>,
    mimetype: string | undefined,
    allowLarge: boolean,
  ): Promise<Entry> {
    const { signal } = this.session;
    let bytes: Uint8Array<ArrayBuffer>;
    let servedType: string | null;
    try {
      const response = await this.download(source.kind === 'plain' ? source.url : source.file.url, signal);
      if (!response.ok) throw new MediaError('unavailable');
      servedType = response.headers.get('Content-Type');
      bytes = await readBody(response, allowLarge ? Infinity : MAX_ATTACHMENT_BYTES);
    } catch (err) {
      throw err instanceof MediaError ? err : new MediaError('unavailable');
    }

    let type = safeMediaType(mimetype);
    if (source.kind === 'encrypted') {
      try {
        bytes = await decryptAttachment(bytes, source.file);
      } catch {
        throw new MediaError('undecryptable');
      }
    } else if (!mimetype) {
      type = safeMediaType(servedType);
    }
    if (signal.aborted) throw new MediaError('unavailable');

    // The other load of the same file (with and without `allowLarge`) may have finished first.
    const existing = this.entries.get(key);
    if (existing) {
      existing.pending = true;
      return existing;
    }
    const entry = { url: URL.createObjectURL(new Blob([bytes], { type })), type, bytes: bytes.length, users: 0, pending: true };
    this.entries.set(key, entry);
    return entry;
  }

  /** Drops the least recently used files over the limit, but never one that is on screen. */
  private evict(): void {
    let total = 0;
    for (const entry of this.entries.values()) total += entry.bytes;
    for (const [key, entry] of this.entries) {
      if (total <= this.maxBytes) return;
      if (entry.users > 0 || entry.pending) continue;
      URL.revokeObjectURL(entry.url);
      this.entries.delete(key);
      total -= entry.bytes;
    }
  }
}
