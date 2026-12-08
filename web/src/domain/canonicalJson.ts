/**
 * RFC 8785 Canonical JSON subset + SHA-256 helpers.
 * Wire-compatible with Halo iOS `CanonicalJSON` (HaloDomain/Coin/CanonicalJSON.swift).
 *
 * Rules:
 * - Allowed: null, boolean, safe integers (-(2^53-1) .. +(2^53-1)), string, array, plain object.
 * - Rejects floats, NaN, Infinity, undefined, duplicate keys, depth > 32.
 * - Object keys sorted lexicographically by UTF-16 code units (standard JS `<` comparison).
 * - No whitespace; -0 normalized to 0.
 */

export const MAX_SAFE_CANONICAL_INT = 9_007_199_254_740_991; // 2^53 - 1
export const MIN_SAFE_CANONICAL_INT = -9_007_199_254_740_991;
const MAX_DEPTH = 32;

export class CanonicalJsonError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'CanonicalJsonError';
  }
}

function compareUtf16(a: string, b: string): number {
  const len = Math.min(a.length, b.length);
  for (let i = 0; i < len; i++) {
    const ca = a.charCodeAt(i);
    const cb = b.charCodeAt(i);
    if (ca !== cb) return ca - cb;
  }
  return a.length - b.length;
}

function serializeValue(value: unknown, depth: number): string {
  if (depth > MAX_DEPTH) {
    throw new CanonicalJsonError('Maximum canonical JSON nesting depth (32) exceeded');
  }
  if (value === null) return 'null';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  if (typeof value === 'number') {
    if (!Number.isFinite(value) || !Number.isInteger(value)) {
      throw new CanonicalJsonError(`Non-integer number not permitted in canonical JSON: ${value}`);
    }
    if (value > MAX_SAFE_CANONICAL_INT || value < MIN_SAFE_CANONICAL_INT) {
      throw new CanonicalJsonError(`Integer out of safe canonical range: ${value}`);
    }
    return Object.is(value, -0) ? '0' : String(value);
  }
  if (typeof value === 'string') {
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) {
    const parts = value.map((item) => serializeValue(item, depth + 1));
    return `[${parts.join(',')}]`;
  }
  if (typeof value === 'object') {
    const record = value as Record<string, unknown>;
    const keys = Object.keys(record)
      .filter((k) => record[k] !== undefined)
      .sort(compareUtf16);
    const parts = keys.map((k) => `${JSON.stringify(k)}:${serializeValue(record[k], depth + 1)}`);
    return `{${parts.join(',')}}`;
  }
  throw new CanonicalJsonError(`Unsupported value type in canonical JSON: ${typeof value}`);
}

export function encodeCanonicalJson(value: unknown): string {
  return serializeValue(value, 0);
}

export function encodeCanonicalJsonBytes(value: unknown): Uint8Array {
  return new TextEncoder().encode(encodeCanonicalJson(value));
}

export async function sha256Bytes(data: Uint8Array): Promise<Uint8Array> {
  const copy = new Uint8Array(data.byteLength);
  copy.set(data);
  const digest = await crypto.subtle.digest('SHA-256', copy.buffer);
  return new Uint8Array(digest);
}

export async function sha256Hex(input: string | Uint8Array): Promise<string> {
  const bytes = typeof input === 'string' ? new TextEncoder().encode(input) : input;
  const digest = await sha256Bytes(bytes);
  return bytesToHex(digest);
}

export function bytesToHex(bytes: Uint8Array): string {
  let hex = '';
  for (let i = 0; i < bytes.length; i++) {
    hex += bytes[i]!.toString(16).padStart(2, '0');
  }
  return hex;
}

export function compareUtf8(a: string, b: string): number {
  const ba = new TextEncoder().encode(a);
  const bb = new TextEncoder().encode(b);
  const len = Math.min(ba.length, bb.length);
  for (let i = 0; i < len; i++) {
    if (ba[i]! !== bb[i]!) return ba[i]! - bb[i]!;
  }
  return ba.length - bb.length;
}
