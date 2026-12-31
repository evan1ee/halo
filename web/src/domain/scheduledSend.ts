/**
 * MSC4140 Delayed Events / Scheduled Send domain helpers (matching iOS `ScheduledMessage.swift`).
 */

export const SCHEDULED_MIN_DELAY_MS = 60_000;

export interface DelayedEventCapabilities {
  enabled: boolean;
  maxDelayMs?: number;
  maxScheduled?: number;
}

export interface ScheduledEventSummary {
  delayId: string;
  roomId: string;
  /** Null when the server didn't say. */
  sendAtMs: number | null;
  /** Null when the text can't be shown, as in an encrypted room. */
  body: string | null;
  eventType: string;
}

export function parseDelayedEventCapabilities(capabilitiesJson: unknown): DelayedEventCapabilities {
  if (!capabilitiesJson || typeof capabilitiesJson !== 'object' || Array.isArray(capabilitiesJson)) {
    return { enabled: false };
  }
  const caps = (capabilitiesJson as Record<string, unknown>).capabilities;
  if (!caps || typeof caps !== 'object' || Array.isArray(caps)) return { enabled: false };
  const delayed = (caps as Record<string, unknown>)['org.matrix.msc4140.delayed_events'];
  if (!delayed || typeof delayed !== 'object' || Array.isArray(delayed)) return { enabled: false };
  const d = delayed as Record<string, unknown>;
  const maxDelayMs = typeof d.max_delay_ms === 'number' && d.max_delay_ms > 0 ? d.max_delay_ms : undefined;
  const maxScheduled = typeof d.max_scheduled === 'number' && d.max_scheduled > 0 ? d.max_scheduled : undefined;
  return {
    enabled: d.enabled !== false && maxDelayMs !== undefined,
    maxDelayMs,
    maxScheduled,
  };
}

/** Reads `GET …/org.matrix.msc4140/delayed_events` as Synapse 1.165.0 answers it. */
export function parseScheduledEvents(json: unknown): ScheduledEventSummary[] {
  const list = json && typeof json === 'object' ? (json as Record<string, unknown>).delayed_events : undefined;
  if (!Array.isArray(list)) throw new Error('Could not read the scheduled messages from this homeserver.');
  return list.flatMap((raw: unknown) => {
    if (!raw || typeof raw !== 'object') return [];
    const entry = raw as Record<string, unknown>;
    const { delay_id: delayId, room_id: roomId, type: eventType, delay_ms: delayMs, delayed_since_ts: sinceTs } = entry;
    if (typeof delayId !== 'string' || !delayId || typeof roomId !== 'string' || !roomId) return [];
    // The list covers all the account's clients. Calls keep delayed state events here that end a membership:
    // they aren't messages, and cancelling one would leave a ghost in the call.
    if ((eventType !== 'm.room.message' && eventType !== 'm.room.encrypted') || entry.state_key !== undefined) return [];
    const body = (entry.content as Record<string, unknown> | null | undefined)?.body;
    return [{
      delayId,
      roomId,
      sendAtMs: typeof sinceTs === 'number' && typeof delayMs === 'number' ? sinceTs + delayMs : null,
      body: eventType === 'm.room.message' && typeof body === 'string' ? body : null,
      eventType,
    }];
  });
}

export function validateScheduledTime(
  targetMs: number,
  nowMs: number,
  maxDelayMs?: number,
): string | null {
  const delay = targetMs - nowMs;
  if (!Number.isFinite(delay) || delay < SCHEDULED_MIN_DELAY_MS) {
    return 'Pick a time at least 1 minute from now.';
  }
  if (maxDelayMs !== undefined && delay > maxDelayMs) {
    const hours = Math.floor(maxDelayMs / 3_600_000);
    return `This homeserver allows scheduling up to ${hours >= 24 ? `${Math.floor(hours / 24)} days` : `${hours} hours`} ahead.`;
  }
  return null;
}
