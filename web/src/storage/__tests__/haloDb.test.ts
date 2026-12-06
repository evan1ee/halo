import { describe, expect, it } from 'vitest';
import { HaloStorage } from '../haloDb';

describe('HaloStorage (Derived IndexedDB)', () => {
  const userA = '@alice:halo.localhost';
  const userB = '@bob:halo.localhost';

  it('enforces monotonic read intents and account isolation on clear', async () => {
    await HaloStorage.upsertReadIntent({
      userId: userA,
      roomId: '!r1:s',
      eventId: '$e2',
      eventTs: 2000,
      confirmed: false,
      updatedAt: 2000,
    });
    // Attempt backwards move — must be ignored
    await HaloStorage.upsertReadIntent({
      userId: userA,
      roomId: '!r1:s',
      eventId: '$e1',
      eventTs: 1000,
      confirmed: false,
      updatedAt: 2001,
    });
    await HaloStorage.upsertReadIntent({
      userId: userB,
      roomId: '!r1:s',
      eventId: '$e5',
      eventTs: 5000,
      confirmed: true,
      updatedAt: 5000,
    });

    const aIntents = await HaloStorage.getReadIntents(userA);
    expect(aIntents.get('!r1:s')?.eventId).toBe('$e2');

    await HaloStorage.clearAccountDerivedData(userA);
    expect((await HaloStorage.getReadIntents(userA)).size).toBe(0);
    // User B untouched (ADR-0031 isolation)
    expect((await HaloStorage.getReadIntents(userB)).get('!r1:s')?.eventId).toBe('$e5');
  });

  it('indexes and searches decrypted messages client-side', async () => {
    await HaloStorage.indexMessages([
      {
        userId: userA,
        roomId: '!r1:s',
        eventId: '$m1',
        sender: '@bob:halo.localhost',
        body: 'Let us meet for ramen at 7pm',
        timestamp: 1000,
      },
      {
        userId: userA,
        roomId: '!r2:s',
        eventId: '$m2',
        sender: '@carol:halo.localhost',
        body: 'Quarterly budget review',
        timestamp: 2000,
      },
    ]);

    const hits = await HaloStorage.searchMessages(userA, 'RAMEN');
    expect(hits).toHaveLength(1);
    expect(hits[0]!.eventId).toBe('$m1');
  });
});
