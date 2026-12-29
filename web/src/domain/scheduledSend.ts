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
  sendAtMs: number;
  body: string;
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
