import { clsx, type ClassValue } from 'clsx';
import { twMerge } from 'tailwind-merge';

export function cn(...inputs: ClassValue[]): string {
  return twMerge(clsx(inputs));
}

/**
 * FNV-1a 32-bit hash for deterministic avatar tint selection (matches iOS AvatarTint).
 */
export function fnv1a32(input: string): number {
  let hash = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193);
  }
  return hash >>> 0;
}

/**
 * FNV-1a 64-bit hash over UTF-8 bytes (matches iOS EffectModule seed derivation).
 */
export function fnv1a64(input: string): bigint {
  const bytes = new TextEncoder().encode(input);
  let hash = 0xcbf29ce484222325n;
  const prime = 0x00000100000001b3n;
  const mask = 0xffffffffffffffffn;
  for (const byte of bytes) {
    hash ^= BigInt(byte);
    hash = (hash * prime) & mask;
  }
  return hash;
}

const AVATAR_HUES = [
  { name: 'blue', light: '#007AFF', dark: '#409CFF' },
  { name: 'teal', light: '#1B8AA0', dark: '#30B0C7' },
  { name: 'pink', light: '#D6244C', dark: '#FF4F75' },
  { name: 'orange', light: '#C26700', dark: '#FF9500' },
  { name: 'green', light: '#1E8A3D', dark: '#34C759' },
  { name: 'mint', light: '#008A84', dark: '#00C7BE' },
  { name: 'neutral', light: '#636366', dark: '#8E8E93' },
] as const;

export function avatarColorFor(seed: string): { light: string; dark: string } {
  const idx = fnv1a32(seed || 'halo') % AVATAR_HUES.length;
  return AVATAR_HUES[idx] ?? AVATAR_HUES[0];
}

export function initialsFor(name: string): string {
  const trimmed = name.trim().replace(/^[@#!]/, '');
  if (!trimmed) return '?';
  const parts = trimmed.split(/[\s._:-]+/).filter(Boolean);
  if (parts.length >= 2) {
    return `${parts[0]![0] ?? ''}${parts[1]![0] ?? ''}`.toUpperCase();
  }
  return trimmed.slice(0, 2).toUpperCase();
}

export function formatRelativeTime(ts: number, now: number = Date.now()): string {
  if (!ts || ts <= 0) return '';
  const diffMs = now - ts;
  const date = new Date(ts);
  const nowDate = new Date(now);
  if (diffMs < 60_000 && diffMs >= -10_000) return 'now';
  if (
    date.getFullYear() === nowDate.getFullYear() &&
    date.getMonth() === nowDate.getMonth() &&
    date.getDate() === nowDate.getDate()
  ) {
    return date.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
  }
  const yesterday = new Date(nowDate);
  yesterday.setDate(nowDate.getDate() - 1);
  if (
    date.getFullYear() === yesterday.getFullYear() &&
    date.getMonth() === yesterday.getMonth() &&
    date.getDate() === yesterday.getDate()
  ) {
    return 'Yesterday';
  }
  if (diffMs < 6 * 86_400_000) {
    return date.toLocaleDateString([], { weekday: 'short' });
  }
  return date.toLocaleDateString([], { month: 'short', day: 'numeric' });
}

export function generateRandomId(length = 6, alphabet = 'abcdefghijklmnopqrstuvwxyz234567'): string {
  const bytes = new Uint8Array(length);
  crypto.getRandomValues(bytes);
  let out = '';
  for (let i = 0; i < length; i++) {
    out += alphabet[bytes[i]! % alphabet.length];
  }
  return out;
}

export function generateBase64UrlToken(byteLength = 16): string {
  const bytes = new Uint8Array(byteLength);
  crypto.getRandomValues(bytes);
  let binary = '';
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function generateUuid(): string {
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return crypto.randomUUID().toLowerCase();
  }
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  bytes[6] = (bytes[6]! & 0x0f) | 0x40;
  bytes[8] = (bytes[8]! & 0x3f) | 0x80;
  const hex = Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}
