import { describe, expect, it } from 'vitest';
import { groupTimelineRows, isStackablePhoto } from '../photoStack';
import { extractKlipyMediaUrl, klipySummaryLabel } from '../klipy';
import { extractPreviewableUrl, parseLinkPreviewResponse, shouldFetchLinkPreview } from '../linkPreview';
import { buildMatrixToUrl, parseMatrixLink } from '../matrixLink';
import { haversineMeters, shouldSendBeaconFix } from '../liveLocation';
import { filterMentionCandidates, findMentionQuery, insertMention } from '../mentions';
import { canDeleteSelection, willDowngradeEncryption } from '../forwarding';
import { parseDelayedEventCapabilities, validateScheduledTime } from '../scheduledSend';
import { parseImagePack, parseStickerPrefs } from '../stickers/imagePack';
import { buildRoomDashboard } from '../roomDashboard';

describe('Milestone 3 timeline, composer & messaging helpers', () => {
  it('groups consecutive plain m.image items from the same sender into photo stacks', () => {
    const base = {
      sender: '@a:s',
      msgtype: 'm.image',
      body: 'photo.jpg',
      mediaFilename: 'photo.jpg',
      media: { encrypted: false, url: 'mxc://s/1' },
      isRedacted: false,
      isSticker: false,
    };
    expect(isStackablePhoto({ ...base, eventId: '$1' })).toBe(true);
    expect(isStackablePhoto({ ...base, eventId: '$2', body: 'Nice sunset!' })).toBe(false);
    const groups = groupTimelineRows([
      { ...base, eventId: '$1' },
      { ...base, eventId: '$2' },
      { ...base, eventId: '$3', sender: '@b:s' },
    ]);
    expect(groups).toHaveLength(2);
    expect(groups[0]!.kind).toBe('photoStack');
    expect(groups[1]!.kind).toBe('single');
  });

  it('detects Klipy GIF/sticker URLs and summarizes them', () => {
    expect(extractKlipyMediaUrl('https://static.klipy.com/ii/abc/cat.gif')?.kind).toBe('gif');
    expect(klipySummaryLabel('https://static2.klipy.com/stickers/dog.webp')).toBe('Sticker');
    expect(extractKlipyMediaUrl('https://evil.com/cat.gif')).toBeNull();
  });

  it('extracts safe previewable URLs and skips matrix.to, credentials, and Klipy', () => {
    expect(extractPreviewableUrl('See https://example.org/post#section.')).toBe('https://example.org/post');
    expect(extractPreviewableUrl('https://user:pass@example.org')).toBeNull();
    expect(extractPreviewableUrl('https://matrix.to/#/@a:s')).toBeNull();
    expect(extractPreviewableUrl('https://static.klipy.com/a.gif')).toBeNull();
    expect(
      shouldFetchLinkPreview({ enabled: false, inEncryptedChats: true, isRoomEncrypted: false }),
    ).toBe(false);
    expect(
      shouldFetchLinkPreview({ enabled: true, inEncryptedChats: false, isRoomEncrypted: true }),
    ).toBe(false);
    expect(parseLinkPreviewResponse('https://example.org', { 'og:title': 'Hi', 'og:image': 'https://bad.img' })).toEqual({
      url: 'https://example.org',
      title: 'Hi',
      description: undefined,
      siteName: undefined,
      imageMxc: undefined,
      imageWidth: undefined,
      imageHeight: undefined,
    });
  });

  it('parses matrix.to and matrix: URIs', () => {
    expect(parseMatrixLink('https://matrix.to/#/@alice:example.org')).toEqual({
      kind: 'user',
      userId: '@alice:example.org',
    });
    expect(parseMatrixLink('https://matrix.to/#/!r:s/$e?via=s')).toEqual({
      kind: 'room',
      roomIdOrAlias: '!r:s',
      eventId: '$e',
      via: ['s'],
    });
    expect(parseMatrixLink('matrix:r/general:example.org/e/ev1')).toEqual({
      kind: 'room',
      roomIdOrAlias: '#general:example.org',
      eventId: '$ev1',
      via: [],
    });
    expect(buildMatrixToUrl('@alice:example.org')).toBe('https://matrix.to/#/%40alice%3Aexample.org');
  });

  it('throttles live location beacons by distance and heartbeat', () => {
    const a = { latitude: 0, longitude: 0, timestampMs: 1_000 };
    expect(shouldSendBeaconFix(null, a)).toBe(true);
    expect(shouldSendBeaconFix(a, { latitude: 0, longitude: 0, timestampMs: 5_000 })).toBe(false);
    expect(shouldSendBeaconFix(a, { latitude: 0, longitude: 0, timestampMs: 65_000 })).toBe(true);
    const far = { latitude: 0.001, longitude: 0, timestampMs: 20_000 };
    expect(haversineMeters(a, far)).toBeGreaterThan(100);
    expect(shouldSendBeaconFix(a, far)).toBe(true);
  });

  it('finds and inserts @ mention autocomplete candidates', () => {
    const found = findMentionQuery('Hello @al', 9);
    expect(found).toEqual({ start: 6, query: 'al' });
    const list = filterMentionCandidates(
      [
        { userId: '@bob:s', displayName: 'Bob' },
        { userId: '@alice:s', displayName: 'Alice' },
      ],
      'al',
    );
    expect(list.map((c) => c.userId)).toEqual(['@alice:s']);
    expect(insertMention('Hello @al', 6, 9, '@alice:s')).toEqual({
      nextText: 'Hello @alice:s ',
      nextCaret: 15,
    });
  });

  it('checks forward encryption downgrade and delete permissions', () => {
    expect(willDowngradeEncryption(true, [{ roomId: '!a:s', isEncrypted: false }])).toBe(true);
    expect(willDowngradeEncryption(true, [{ roomId: '!a:s', isEncrypted: true }])).toBe(false);
    expect(canDeleteSelection([{ isOwn: true }, { isOwn: false }], { canRedactOwn: true, canRedactOther: false })).toBe(false);
    expect(canDeleteSelection([{ isOwn: true }, { isOwn: false }], { canRedactOwn: true, canRedactOther: true })).toBe(true);
  });

  it('validates MSC4140 delayed event capabilities & schedule times', () => {
    expect(
      parseDelayedEventCapabilities({ capabilities: { 'org.matrix.msc4140.delayed_events': { max_delay_ms: 86_400_000 } } }),
    ).toEqual({ enabled: true, maxDelayMs: 86_400_000, maxScheduled: undefined });
    expect(validateScheduledTime(1_000 + 10_000, 1_000)).not.toBeNull();
    expect(validateScheduledTime(1_000 + 120_000, 1_000, 86_400_000)).toBeNull();
  });

  it('parses MSC2545 image packs strictly requiring mxc:// URLs and sticker prefs', () => {
    const pack = parseImagePack('!p:s', 'pack', {
      pack: { display_name: 'Cats' },
      images: {
        wave: { url: 'mxc://s/wave', usage: ['sticker', 'emoticon'] },
        bad: { url: 'https://evil.example/a.png' },
      },
    });
    expect(pack?.entries).toHaveLength(1);
    expect(pack?.entries[0]?.shortcode).toBe('wave');
    expect(parseStickerPrefs({ version: 1, favourites: [{ room: '!p:s', pack: 'pack', shortcode: 'wave' }], recents: [] }).favourites).toHaveLength(1);
  });

  it('computes RoomDashboard needsMe accurately', () => {
    const snap = buildRoomDashboard({
      lists: [],
      ledgers: [],
      polls: [],
      cards: [],
      badges: [
        {
          awardEventId: '$a1',
          awardId: 'aw1',
          badgeId: 'b1',
          definition: {
            eventId: '$d1',
            badgeId: 'b1',
            rev: 1,
            status: 'active',
            name: 'Star',
            description: '',
            artwork: { shape: 'medal', material: 'gold', symbol: 'star.fill' },
            sender: '@admin:s',
            timestamp: 1000,
          },
          issuer: '@admin:s',
          recipient: '@me:s',
          issuedAt: 1000,
          status: 'pending',
        },
      ],
      myUserId: '@me:s',
      nowMs: 2000,
    });
    expect(snap.pendingBadgesCount).toBe(1);
    expect(snap.needsMe).toBe(true);
  });
});
