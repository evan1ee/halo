import { describe, expect, it } from 'vitest';
import { parseGlobalNotificationDefaults, parseRoomNotificationMode } from '../notificationRules';
import { formatOutgoingMessage, richHtmlToMarkdown } from '../outgoingRichText';
import { extractTermsPolicies } from '../registrationTerms';
import { parseRichText, safeMxcUrl } from '../richText';
import { isSoleRoomAdmin } from '../roomAdmin';

describe('Milestone 7 parity domain helpers', () => {
  describe('MSC2545 inline emoticons in richText & outgoingRichText', () => {
    it('validates strict mxc:// URIs only', () => {
      expect(safeMxcUrl('mxc://halo.test/abc123')).toBe('mxc://halo.test/abc123');
      expect(safeMxcUrl('https://evil.example/a.png')).toBeNull();
      expect(safeMxcUrl('mxc://halo.test/../secret')).toBeNull();
      expect(safeMxcUrl('mxc://halo.test/a/b')).toBeNull();
      expect(safeMxcUrl('mxc://halo.test/a b')).toBeNull();
      expect(safeMxcUrl('mxc:///missing')).toBeNull();
      expect(safeMxcUrl(null)).toBeNull();
    });

    it('emits emoticon node only for data-mx-emoticon with valid mxc://', () => {
      expect(
        parseRichText('hi <img data-mx-emoticon src="mxc://halo.test/cat1" alt=":cat:" height="24">!'),
      ).toEqual(['hi ', { kind: 'emoticon', mxcUrl: 'mxc://halo.test/cat1', alt: ':cat:' }, '!']);

      // Non-mxc even with data-mx-emoticon stays plain alt text.
      expect(
        parseRichText('<img data-mx-emoticon src="https://evil.example/cat.png" alt=":cat:">'),
      ).toEqual([':cat:']);

      // Traversal in mxc:// stays plain alt text.
      expect(
        parseRichText('<img data-mx-emoticon src="mxc://halo.test/../x" alt=":bad:">'),
      ).toEqual([':bad:']);

      // Plain img with mxc:// without data-mx-emoticon never renders as emoticon.
      expect(parseRichText('<img src="mxc://halo.test/cat1" alt=":cat:">')).toEqual([':cat:']);
      expect(parseRichText('<img src="mxc://halo.test/cat1">')).toBeNull();
    });

    it('expands :shortcode: outside code spans and round-trips via richHtmlToMarkdown', () => {
      const emoticons = new Map([['party', 'mxc://halo.test/party']]);
      const out = formatOutgoingMessage('Let us :party: not `:party:`', { emoticons });
      expect(out.body).toBe('Let us :party: not `:party:`');
      expect(out.formattedBody).toContain('data-mx-emoticon src="mxc://halo.test/party"');
      expect(out.formattedBody).toContain('<code>:party:</code>');
      expect(richHtmlToMarkdown(out.formattedBody!, out.body)).toBe('Let us :party: not `:party:`');
    });
  });

  describe('notificationRules parsers', () => {
    it('parses global defaults and mention rules', () => {
      const rules = {
        global: {
          underride: [
            { rule_id: '.m.rule.room_one_to_one', enabled: true, actions: ['notify', { set_tweak: 'sound', value: 'default' }] },
            { rule_id: '.m.rule.encrypted_room_one_to_one', enabled: true, actions: ['notify'] },
            { rule_id: '.m.rule.message', enabled: true, actions: [] },
            { rule_id: '.m.rule.encrypted', enabled: true, actions: ['dont_notify'] },
          ],
          override: [
            { rule_id: '.m.rule.is_user_mention', enabled: true, actions: ['notify'] },
            { rule_id: '.m.rule.is_room_mention', enabled: false, actions: ['notify'] },
          ],
        },
      };
      expect(parseGlobalNotificationDefaults(rules)).toEqual({
        directChats: 'allMessages',
        groupChats: 'mentionsAndKeywords',
        userMentions: true,
        roomMentions: false,
      });
    });

    it('parses per-room notification modes per Matrix spec §13.14', () => {
      expect(
        parseRoomNotificationMode(
          { global: { override: [{ rule_id: '!r1:h', enabled: true, actions: [] }] } },
          '!r1:h',
        ),
      ).toBe('mute');
      expect(
        parseRoomNotificationMode(
          { global: { room: [{ rule_id: '!r2:h', enabled: true, actions: ['notify'] }] } },
          '!r2:h',
        ),
      ).toBe('allMessages');
      expect(
        parseRoomNotificationMode(
          { global: { room: [{ rule_id: '!r3:h', enabled: true, actions: ['dont_notify'] }] } },
          '!r3:h',
        ),
      ).toBe('mentionsOnly');
      expect(parseRoomNotificationMode({ global: {} }, '!r4:h')).toBe('default');
    });
  });

  describe('isSoleRoomAdmin', () => {
    it('detects sole admin accurately including Room v12 creators and solo rooms', () => {
      const twoMembers = [
        { userId: '@me:h', membership: 'join', powerLevel: 100 },
        { userId: '@other:h', membership: 'join', powerLevel: 0 },
      ];
      expect(isSoleRoomAdmin(twoMembers, '@me:h', {})).toBe(true);
      expect(isSoleRoomAdmin(twoMembers, '@other:h', {})).toBe(false);

      const twoAdmins = [
        { userId: '@me:h', membership: 'join', powerLevel: 100 },
        { userId: '@other:h', membership: 'join', powerLevel: 100 },
      ];
      expect(isSoleRoomAdmin(twoAdmins, '@me:h', {})).toBe(false);

      // Solo room (no other joined members) should not warn.
      expect(isSoleRoomAdmin([{ userId: '@me:h', membership: 'join', powerLevel: 100 }], '@me:h', {})).toBe(false);

      // Room v12 creator with PL 0 is still an admin.
      const v12 = [
        { userId: '@creator:h', membership: 'join', powerLevel: 0 },
        { userId: '@member:h', membership: 'join', powerLevel: 50 },
      ];
      expect(isSoleRoomAdmin(v12, '@creator:h', { room_version: '12', creator: '@creator:h' })).toBe(true);
    });
  });

  describe('extractTermsPolicies', () => {
    it('accepts HTTPS policy URLs and rejects non-HTTPS URLs', () => {
      expect(
        extractTermsPolicies({
          'm.login.terms': {
            policies: {
              privacy: { version: '1', en: { name: 'Privacy', url: 'https://halo.example/privacy' } },
            },
          },
        }),
      ).toEqual([{ key: 'privacy', name: 'Privacy', url: 'https://halo.example/privacy' }]);

      expect(
        extractTermsPolicies({
          'm.login.terms': {
            policies: {
              privacy: { version: '1', en: { name: 'Privacy', url: 'http://bad.example/privacy' } },
            },
          },
        }),
      ).toBeNull();
    });
  });
});
