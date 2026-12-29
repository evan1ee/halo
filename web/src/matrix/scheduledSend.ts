import type { MatrixClient } from 'matrix-js-sdk';
import {
  parseDelayedEventCapabilities,
  type DelayedEventCapabilities,
  type ScheduledEventSummary,
} from '@/domain/scheduledSend';
import { formatOutgoingMessage, buildFormattedMessageFields } from '@/domain/outgoingRichText';

export async function fetchDelayedEventCapabilities(
  client: MatrixClient,
): Promise<DelayedEventCapabilities> {
  try {
    const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
    const token = client.getAccessToken();
    const resp = await fetch(`${baseUrl}/_matrix/client/v3/capabilities`, {
      headers: token ? { Authorization: `Bearer ${token}` } : {},
    });
    if (!resp.ok) return { enabled: false };
    const json: unknown = await resp.json();
    return parseDelayedEventCapabilities(json);
  } catch {
    return { enabled: false };
  }
}

export async function scheduleTextMessage(
  client: MatrixClient,
  roomId: string,
  body: string,
  delayMs: number,
  options?: { replyToEventId?: string },
): Promise<string> {
  const formatted = formatOutgoingMessage(body);
  const content: Record<string, unknown> = buildFormattedMessageFields(formatted);
  if (options?.replyToEventId) {
    content['m.relates_to'] = { 'm.in_reply_to': { event_id: options.replyToEventId } };
  }
  if (formatted.mentions.length > 0) {
    content['m.mentions'] = { user_ids: formatted.mentions };
  }

  const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
  const token = client.getAccessToken();
  const txnId = `halo_sched_${Date.now()}_${Math.random().toString(36).slice(2, 10)}`;
  const url = `${baseUrl}/_matrix/client/v3/rooms/${encodeURIComponent(roomId)}/send/m.room.message/${encodeURIComponent(txnId)}?org.matrix.msc4140.delay=${Math.round(delayMs)}`;

  const resp = await fetch(url, {
    method: 'PUT',
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: JSON.stringify(content),
  });
  if (!resp.ok) {
    throw new Error(`Could not schedule message (${resp.status}).`);
  }
  const json = (await resp.json()) as { delay_id?: string };
  if (!json.delay_id) throw new Error('Homeserver did not return a delay_id.');
  return json.delay_id;
}

export async function listScheduledEvents(client: MatrixClient): Promise<ScheduledEventSummary[]> {
  try {
    const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
    const token = client.getAccessToken();
    const resp = await fetch(`${baseUrl}/_matrix/client/unstable/org.matrix.msc4140/delayed_events`, {
      headers: token ? { Authorization: `Bearer ${token}` } : {},
    });
    if (!resp.ok) return [];
    const json = (await resp.json()) as { scheduled?: Array<Record<string, unknown>> };
    const list = Array.isArray(json.scheduled) ? json.scheduled : [];
    return list.flatMap((entry) => {
      const delayId = typeof entry.delay_id === 'string' ? entry.delay_id : '';
      const roomId = typeof entry.room_id === 'string' ? entry.room_id : '';
      const sendAtMs = typeof entry.send_ts === 'number' ? entry.send_ts : 0;
      const content = (entry.content && typeof entry.content === 'object' ? entry.content : {}) as Record<string, unknown>;
      const body = typeof content.body === 'string' ? content.body : '(Encrypted message)';
      const eventType = typeof entry.type === 'string' ? entry.type : 'm.room.message';
      return delayId && roomId ? [{ delayId, roomId, sendAtMs, body, eventType }] : [];
    });
  } catch {
    return [];
  }
}

export async function updateDelayedEvent(
  client: MatrixClient,
  delayId: string,
  action: 'cancel' | 'send',
): Promise<void> {
  const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
  const token = client.getAccessToken();
  const resp = await fetch(
    `${baseUrl}/_matrix/client/unstable/org.matrix.msc4140/delayed_events/${encodeURIComponent(delayId)}`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: JSON.stringify({ action }),
    },
  );
  if (!resp.ok) {
    throw new Error(`Could not ${action} scheduled message (${resp.status}).`);
  }
}
