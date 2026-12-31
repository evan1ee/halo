import type { MatrixClient } from 'matrix-js-sdk';
import {
  parseDelayedEventCapabilities,
  parseScheduledEvents,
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
  // Fail closed: never send plaintext in an encrypted room if crypto isn't initialized.
  if (client.isRoomEncrypted(roomId) && !client.getCrypto()) {
    throw new Error('Encryption is not ready; refusing to schedule plaintext message in an encrypted room.');
  }

  const formatted = formatOutgoingMessage(body);
  const content: Record<string, unknown> = buildFormattedMessageFields(formatted);
  if (options?.replyToEventId) {
    content['m.relates_to'] = { 'm.in_reply_to': { event_id: options.replyToEventId } };
  }
  if (formatted.mentions.length > 0) {
    content['m.mentions'] = { user_ids: formatted.mentions };
  }

  // Routes through matrix-js-sdk's encryptEventIfNeeded so encrypted rooms send Megolm ciphertext.
  const resp = await client._unstable_sendDelayedEvent(
    roomId,
    Math.round(delayMs),
    null,
    'm.room.message' as never,
    content as never,
  );
  if (!resp.delay_id) throw new Error('Homeserver did not return a delay_id.');
  return resp.delay_id;
}

/** Throws when the list can't be read: an unreadable list must not look like "nothing is waiting". */
export async function listScheduledEvents(client: MatrixClient): Promise<ScheduledEventSummary[]> {
  const baseUrl = client.getHomeserverUrl().replace(/\/+$/, '');
  const token = client.getAccessToken();
  const resp = await fetch(`${baseUrl}/_matrix/client/unstable/org.matrix.msc4140/delayed_events`, {
    headers: token ? { Authorization: `Bearer ${token}` } : {},
  });
  if (!resp.ok) throw new Error(`Could not load scheduled messages (${resp.status}).`);
  return parseScheduledEvents(await resp.json());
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
  if (resp.status === 404) {
    // The server forgets an event once it is sent, cancelled or failed, so 404 never says which.
    throw new Error('This message is no longer waiting. Check the chat to see whether it was sent.');
  }
  if (!resp.ok) {
    throw new Error(`Could not ${action} scheduled message (${resp.status}).`);
  }
}
