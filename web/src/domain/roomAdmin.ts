/**
 * Room administration policies (matching iOS `RoomAdminState.swift`, `RoomServerACL.swift`,
 * `RoomPowerLevelsPolicy.swift`, and `RoomExport.swift`).
 * Handles Matrix Room v12 creator infinite power levels explicitly.
 */

export interface RoomAdminCapabilities {
  isRoomV12OrHigher: boolean;
  isCreator: boolean;
  ownPowerLevel: number | 'infinite';
  canChangeName: boolean;
  canChangeTopic: boolean;
  canChangeAvatar: boolean;
  canInvite: boolean;
  canKick: boolean;
  canBan: boolean;
  canUnban: boolean;
  canRedact: boolean;
  canChangeAddresses: boolean;
  canChangeJoinRules: boolean;
  canChangeHistoryVisibility: boolean;
  canChangePowerLevels: boolean;
  canChangeServerACL: boolean;
  canUpgradeRoom: boolean;
  canEnableEncryption: boolean;
}

export interface RoomAdminInput {
  userId: string;
  isDirect: boolean;
  isEncrypted: boolean;
  hasTombstone: boolean;
  createContent: Record<string, unknown>;
  powerLevels: Record<string, unknown>;
}

function asNum(value: unknown, fallback: number): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : fallback;
}

function asRecord(value: unknown): Record<string, unknown> {
  return value && typeof value === 'object' && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}

export function roomVersionNumber(createContent: Record<string, unknown>): number {
  const raw = typeof createContent.room_version === 'string' ? createContent.room_version : '1';
  const match = /^(\d+)/.exec(raw);
  return match ? Number(match[1]) : 1;
}

export function isRoomCreator(createContent: Record<string, unknown>, userId: string, creatorFallback?: string): boolean {
  const creators = createContent.additional_creators ?? createContent.creators;
  if (Array.isArray(creators) && creators.includes(userId)) return true;
  if (createContent.creator === userId) return true;
  return creatorFallback === userId;
}

/**
 * Returns true iff there is at least one other joined member, `myUserId` is an admin
 * (power level >= 100 or Room v12 creator), and no other joined member is an admin.
 */
export function isSoleRoomAdmin(
  members: ReadonlyArray<{ userId: string; membership: string; powerLevel: number }>,
  myUserId: string,
  createContent: Record<string, unknown>,
  creatorFallback?: string,
): boolean {
  const joined = members.filter((m) => m.membership === 'join');
  if (joined.length <= 1) return false;
  const isV12 = roomVersionNumber(createContent) >= 12;
  const isAdmin = (m: { userId: string; powerLevel: number }) =>
    m.powerLevel >= 100 || (isV12 && isRoomCreator(createContent, m.userId, creatorFallback));

  const me = joined.find((m) => m.userId === myUserId);
  if (!me || !isAdmin(me)) return false;
  return !joined.some((m) => m.userId !== myUserId && isAdmin(m));
}

export function computeRoomAdminCapabilities(
  input: RoomAdminInput,
  creatorFallback?: string,
): RoomAdminCapabilities {
  const version = roomVersionNumber(input.createContent);
  const isV12 = version >= 12;
  const creator = isRoomCreator(input.createContent, input.userId, creatorFallback);
  const pl = input.powerLevels;
  const users = asRecord(pl.users);
  const events = asRecord(pl.events);
  const usersDefault = asNum(pl.users_default, 0);
  const stateDefault = asNum(pl.state_default, 50);

  const ownPL: number | 'infinite' = isV12 && creator ? 'infinite' : asNum(users[input.userId], usersDefault);
  const meets = (threshold: number) => ownPL === 'infinite' || ownPL >= threshold;
  const stateThreshold = (eventType: string) => asNum(events[eventType], stateDefault);

  const active = !input.isDirect && !input.hasTombstone;
  const canKick = active && meets(asNum(pl.kick, 50));
  const canBan = active && meets(asNum(pl.ban, 50));

  return {
    isRoomV12OrHigher: isV12,
    isCreator: creator,
    ownPowerLevel: ownPL,
    canChangeName: !input.hasTombstone && meets(stateThreshold('m.room.name')),
    canChangeTopic: !input.hasTombstone && meets(stateThreshold('m.room.topic')),
    canChangeAvatar: !input.hasTombstone && meets(stateThreshold('m.room.avatar')),
    canInvite: !input.hasTombstone && meets(asNum(pl.invite, 0)),
    canKick,
    canBan,
    canUnban: canBan && canKick,
    canRedact: meets(asNum(pl.redact, 50)),
    canChangeAddresses: active && meets(stateThreshold('m.room.canonical_alias')),
    canChangeJoinRules: active && meets(stateThreshold('m.room.join_rules')),
    canChangeHistoryVisibility: active && meets(stateThreshold('m.room.history_visibility')),
    canChangePowerLevels: active && meets(stateThreshold('m.room.power_levels')),
    canChangeServerACL: active && meets(stateThreshold('m.room.server_acl')),
    canUpgradeRoom: active && meets(stateThreshold('m.room.tombstone')),
    canEnableEncryption: !input.isEncrypted && !input.hasTombstone && meets(stateThreshold('m.room.encryption')),
  };
}

// --- Matrix Server ACL (`m.room.server_acl`) ---

export interface RoomServerACL {
  allow: string[];
  deny: string[];
  allowIpLiterals: boolean;
}

export function normalizeAclPattern(raw: string): string | null {
  const trimmed = raw.trim().toLowerCase();
  if (!trimmed || /\s/.test(trimmed)) return null;
  return trimmed;
}

export function matchesMatrixGlob(server: string, pattern: string): boolean {
  const text = server.toLowerCase();
  const pat = pattern.toLowerCase();
  let ti = 0;
  let pi = 0;
  let lastStar = -1;
  let matchIdx = 0;
  while (ti < text.length) {
    if (pi < pat.length && (pat[pi] === '?' || pat[pi] === text[ti])) {
      ti += 1;
      pi += 1;
    } else if (pi < pat.length && pat[pi] === '*') {
      lastStar = pi;
      matchIdx = ti;
      pi += 1;
    } else if (lastStar !== -1) {
      pi = lastStar + 1;
      matchIdx += 1;
      ti = matchIdx;
    } else {
      return false;
    }
  }
  while (pi < pat.length && pat[pi] === '*') pi += 1;
  return pi === pat.length;
}

export function isIpLiteral(server: string): boolean {
  const value = server.trim();
  if (!value) return false;
  if (value.startsWith('[')) return value.includes(']');
  if ((value.match(/:/g) ?? []).length >= 2) return true;
  const host = value.split(':')[0] ?? value;
  const octets = host.split('.');
  if (octets.length !== 4) return false;
  return octets.every((o) => /^\d{1,3}$/.test(o) && Number(o) >= 0 && Number(o) <= 255);
}

export function isServerAllowedByAcl(server: string, acl: RoomServerACL): boolean {
  if (!acl.allowIpLiterals && isIpLiteral(server)) return false;
  if (acl.deny.some((p) => matchesMatrixGlob(server, p))) return false;
  return acl.allow.some((p) => matchesMatrixGlob(server, p));
}

export function validateServerAcl(acl: RoomServerACL, ownServer: string): string[] {
  const issues: string[] = [];
  for (const p of [...acl.allow, ...acl.deny]) {
    if (!normalizeAclPattern(p)) issues.push(`Invalid pattern: "${p}"`);
  }
  if (acl.allow.length === 0) {
    issues.push('Allow list cannot be empty.');
  } else if (ownServer && !isServerAllowedByAcl(ownServer, acl)) {
    issues.push(`These rules would lock out your own server (${ownServer}).`);
  }
  return issues;
}

// --- Encrypted Room Export (`one.mbm.halo.room_export.v1`) ---
// Bit-for-bit interoperable with iOS `CryptoKitRoomExportEncryptor`:
// PBKDF2-HMAC-SHA256 (100,000 iterations, 16-byte salt, 32-byte key) + AES-256-GCM (12-byte nonce, separate 16-byte tag).

export const ROOM_EXPORT_FORMAT = 'one.mbm.halo.room_export.v1';
export const ROOM_EXPORT_PBKDF2_ITERATIONS = 100_000;

export interface EncryptedRoomExportEnvelope {
  format: typeof ROOM_EXPORT_FORMAT;
  kdf: 'pbkdf2-sha256';
  iterations: number;
  salt: string;
  nonce: string;
  ciphertext: string;
  tag: string;
}

function bytesToBase64(bytes: Uint8Array): string {
  let binary = '';
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary);
}

function base64ToBytes(b64: string): Uint8Array<ArrayBuffer> {
  const binary = atob(b64);
  const buf = new ArrayBuffer(binary.length);
  const out = new Uint8Array(buf);
  for (let i = 0; i < binary.length; i++) out[i] = binary.charCodeAt(i);
  return out;
}

async function deriveAesKey(passphrase: string, salt: Uint8Array<ArrayBuffer>, iterations: number): Promise<CryptoKey> {
  const raw = new TextEncoder().encode(passphrase);
  const keyMaterial = await crypto.subtle.importKey('raw', raw, 'PBKDF2', false, ['deriveKey']);
  return crypto.subtle.deriveKey(
    { name: 'PBKDF2', hash: 'SHA-256', salt, iterations },
    keyMaterial,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt'],
  );
}

export async function encryptRoomExport(
  documentJson: string,
  passphrase: string,
): Promise<EncryptedRoomExportEnvelope> {
  if (passphrase.length < 8) throw new Error('Passphrase must be at least 8 characters.');
  const saltBuf = new ArrayBuffer(16);
  const salt = new Uint8Array(saltBuf);
  const nonceBuf = new ArrayBuffer(12);
  const nonce = new Uint8Array(nonceBuf);
  crypto.getRandomValues(salt);
  crypto.getRandomValues(nonce);

  const key = await deriveAesKey(passphrase, salt, ROOM_EXPORT_PBKDF2_ITERATIONS);
  const plaintext = new TextEncoder().encode(documentJson);
  const sealed = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv: nonce, tagLength: 128 }, key, plaintext));
  const ciphertext = sealed.slice(0, sealed.length - 16);
  const tag = sealed.slice(sealed.length - 16);

  return {
    format: ROOM_EXPORT_FORMAT,
    kdf: 'pbkdf2-sha256',
    iterations: ROOM_EXPORT_PBKDF2_ITERATIONS,
    salt: bytesToBase64(salt),
    nonce: bytesToBase64(nonce),
    ciphertext: bytesToBase64(ciphertext),
    tag: bytesToBase64(tag),
  };
}

export async function decryptRoomExport(
  envelope: EncryptedRoomExportEnvelope,
  passphrase: string,
): Promise<string> {
  if (envelope.format !== ROOM_EXPORT_FORMAT) throw new Error('Unsupported export format.');
  const salt = base64ToBytes(envelope.salt);
  const nonce = base64ToBytes(envelope.nonce);
  const ciphertext = base64ToBytes(envelope.ciphertext);
  const tag = base64ToBytes(envelope.tag);

  const combined = new Uint8Array(new ArrayBuffer(ciphertext.length + tag.length));
  combined.set(ciphertext, 0);
  combined.set(tag, ciphertext.length);

  const key = await deriveAesKey(passphrase, salt, envelope.iterations);
  const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: nonce, tagLength: 128 }, key, combined);
  return new TextDecoder().decode(plain);
}
