import { MatrixError, MatrixEvent, type MatrixClient } from 'matrix-js-sdk';
import { ReceiptType } from 'matrix-js-sdk/lib/@types/read_receipts';
import { HaloStorage } from '@/storage/haloDb';

type ReceiptClient = Pick<MatrixClient, 'getRoom' | 'getUserId' | 'sendReadReceipt'>;
type ReceiptStorage = Pick<typeof HaloStorage, 'confirmReadIntent' | 'getReadIntents' | 'upsertReadIntent'>;

const FIRST_RETRY_MS = 1_000;
const LAST_RETRY_MS = 300_000;

/**
 * Tells the server what was read here. The position is stored first, so the room clears at once and a receipt that couldn't be
 * sent is sent later, also after a reload. It counts as confirmed only when the server took it and has synced since: before
 * that its unread counts may still be the old ones. The rules are in docs/matrix/UNREAD_STATE.md, section 6.
 */
export class ReadReceipts {
  /** Room to the event that still has to be sent. */
  private readonly unsent = new Map<string, string>();
  /** Room to the event the server took, until the next sync. */
  private readonly accepted = new Map<string, string>();
  private running: Promise<void> | null = null;
  private timer: ReturnType<typeof setTimeout> | null = null;
  private failures = 0;
  private isDisposed = false;

  constructor(
    private readonly client: ReceiptClient,
    /** Called when a room may look read or unread now. */
    private readonly onChange: () => void,
    private readonly storage: ReceiptStorage = HaloStorage,
  ) {}

  /** Sends what an earlier page left unsent. */
  async start(): Promise<void> {
    const userId = this.client.getUserId();
    if (!userId) return;
    const intents = await this.storage.getReadIntents(userId);
    for (const [roomId, intent] of intents) {
      // Something read since then is newer.
      if (!intent.confirmed && !this.unsent.has(roomId)) this.unsent.set(roomId, intent.eventId);
    }
    await this.flush();
  }

  dispose(): void {
    this.isDisposed = true;
    if (this.timer) clearTimeout(this.timer);
    this.unsent.clear();
    this.accepted.clear();
  }

  /** The person has read `roomId` up to its newest loaded event. */
  async readToEnd(roomId: string): Promise<void> {
    const userId = this.client.getUserId();
    const events = this.client.getRoom(roomId)?.getLiveTimeline().getEvents() ?? [];
    // A message still being sent has no event ID the server knows.
    const latest = events.filter((event) => event.status === null && event.getId()?.startsWith('$')).at(-1);
    const eventId = latest?.getId();
    if (!userId || !latest || !eventId) return;
    const held = (await this.storage.getReadIntents(userId)).get(roomId);
    if (held?.eventId !== eventId) {
      const isAdvance = await this.storage.upsertReadIntent(
        { userId, roomId, eventId, eventTs: latest.getTs(), confirmed: false, updatedAt: Date.now() },
        // The order of the messages decides, not their clocks, which differ between servers.
        { advancesOrder: events.some((event) => event.getId() === held?.eventId) },
      );
      if (!isAdvance) return;
      this.onChange();
    }
    // Sent again even when it is confirmed: a room that still counts as unread is corrected by opening it.
    this.accepted.delete(roomId);
    this.unsent.set(roomId, eventId);
    await this.flush();
  }

  /** The server has answered a sync, so its counts include every receipt it took before. */
  async synced(): Promise<void> {
    const userId = this.client.getUserId();
    if (!userId || this.accepted.size === 0) return;
    const confirmed = [...this.accepted];
    this.accepted.clear();
    for (const [roomId, eventId] of confirmed) await this.storage.confirmReadIntent(userId, roomId, eventId);
    this.onChange();
  }

  /** Sends everything unsent now, without waiting for the next retry. */
  flush(): Promise<void> {
    if (this.timer) clearTimeout(this.timer);
    this.timer = null;
    this.running ??= this.sendAll().finally(() => {
      this.running = null;
    });
    return this.running;
  }

  private async sendAll(): Promise<void> {
    const failed = new Set<string>();
    for (;;) {
      // Looked up each time: something may be read while a receipt is on its way.
      const next = [...this.unsent].find(([, eventId]) => !failed.has(eventId));
      if (!next || this.isDisposed) break;
      const [roomId, eventId] = next;
      const result = await this.send(roomId, eventId);
      if (this.isDisposed) return;
      if (result === 'retry') {
        failed.add(eventId);
        continue;
      }
      if (this.unsent.get(roomId) === eventId) {
        this.unsent.delete(roomId);
        if (result === 'accepted') this.accepted.set(roomId, eventId);
      }
    }
    if (failed.size === 0) {
      this.failures = 0;
      return;
    }
    const delay = Math.min(FIRST_RETRY_MS * 2 ** this.failures, LAST_RETRY_MS);
    this.failures += 1;
    this.timer = setTimeout(() => void this.flush(), delay);
  }

  private async send(roomId: string, eventId: string): Promise<'accepted' | 'refused' | 'retry'> {
    const event =
      this.client.getRoom(roomId)?.findEventById(eventId) ?? new MatrixEvent({ event_id: eventId, room_id: roomId });
    try {
      // Unthreaded, so that it covers messages in threads too (D17).
      await this.client.sendReadReceipt(event, ReceiptType.Read, true);
      return 'accepted';
    } catch (error) {
      // The server won't take this one, however often it is sent; the position stays unconfirmed.
      const status = error instanceof MatrixError ? error.httpStatus : undefined;
      const isRefused = status !== undefined && status >= 400 && status < 500 && status !== 401 && status !== 429;
      return isRefused ? 'refused' : 'retry';
    }
  }
}
