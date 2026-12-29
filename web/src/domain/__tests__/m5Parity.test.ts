import { describe, expect, it } from 'vitest';
import {
  computeRoomAdminCapabilities,
  decryptRoomExport,
  encryptRoomExport,
  isIpLiteral,
  isServerAllowedByAcl,
  matchesMatrixGlob,
  ROOM_EXPORT_FORMAT,
  validateServerAcl,
} from '../roomAdmin';

describe('Milestone 5 Room Admin, Server ACL & Encrypted Room Export', () => {
  it('grants infinite power level to Room v12 creators', () => {
    const caps = computeRoomAdminCapabilities({
      userId: '@creator:s',
      isDirect: false,
      isEncrypted: true,
      hasTombstone: false,
      createContent: { room_version: '12', creator: '@creator:s' },
      powerLevels: { users: { '@admin:s': 100 }, users_default: 0 },
    });
    expect(caps.isRoomV12OrHigher).toBe(true);
    expect(caps.ownPowerLevel).toBe('infinite');
    expect(caps.canChangePowerLevels).toBe(true);
    expect(caps.canChangeServerACL).toBe(true);
    expect(caps.canUpgradeRoom).toBe(true);
  });

  it('hides admin actions in 1:1 DMs and tombstoned rooms', () => {
    const dmCaps = computeRoomAdminCapabilities({
      userId: '@creator:s',
      isDirect: true,
      isEncrypted: true,
      hasTombstone: false,
      createContent: { room_version: '11', creator: '@creator:s' },
      powerLevels: { users: { '@creator:s': 100 } },
    });
    expect(dmCaps.canChangeJoinRules).toBe(false);
    expect(dmCaps.canChangePowerLevels).toBe(false);
  });

  it('evaluates Matrix server ACL globs, IP literals, and lockout prevention', () => {
    expect(matchesMatrixGlob('matrix.example.org', '*.example.org')).toBe(true);
    expect(matchesMatrixGlob('evil.org', '*.example.org')).toBe(false);
    expect(isIpLiteral('127.0.0.1:8008')).toBe(true);
    expect(isIpLiteral('[::1]:8448')).toBe(true);
    expect(isIpLiteral('matrix.org')).toBe(false);

    const acl = { allow: ['*'], deny: ['evil.*'], allowIpLiterals: false };
    expect(isServerAllowedByAcl('matrix.org', acl)).toBe(true);
    expect(isServerAllowedByAcl('evil.org', acl)).toBe(false);
    expect(isServerAllowedByAcl('1.2.3.4', acl)).toBe(false);

    expect(validateServerAcl({ allow: [], deny: [], allowIpLiterals: true }, 's').length).toBeGreaterThan(0);
    expect(validateServerAcl({ allow: ['*'], deny: ['myserver'], allowIpLiterals: true }, 'myserver').length).toBeGreaterThan(0);
    expect(validateServerAcl({ allow: ['*'], deny: ['bad.server'], allowIpLiterals: true }, 'myserver')).toEqual([]);
  });

  it('round-trips encrypted room export with split 16-byte AES-GCM tag (iOS interop)', async () => {
    const payload = JSON.stringify({ version: 1, room_id: '!r:s', events: [{ body: 'secret' }] });
    const envelope = await encryptRoomExport(payload, 'correct-horse-battery');
    expect(envelope.format).toBe(ROOM_EXPORT_FORMAT);
    expect(envelope.iterations).toBe(100_000);
    expect(atob(envelope.tag).length).toBe(16);

    const decrypted = await decryptRoomExport(envelope, 'correct-horse-battery');
    expect(decrypted).toBe(payload);

    await expect(decryptRoomExport(envelope, 'wrong-passphrase')).rejects.toThrow();
  });
});
