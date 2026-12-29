import type { MatrixClient } from 'matrix-js-sdk';
import type {
  NotificationDefaultChoice,
  PushRulesDocument,
  RoomNotificationMode,
} from '@/domain/notificationRules';

const NOTIFY_ACTIONS = ['notify', { set_tweak: 'sound', value: 'default' }];
const SILENT_ACTIONS: unknown[] = [];

function authHeaders(client: MatrixClient, json = false): HeadersInit {
  const token = client.getAccessToken();
  return {
    ...(json ? { 'Content-Type': 'application/json' } : {}),
    ...(token ? { Authorization: `Bearer ${token}` } : {}),
  };
}

function baseUrlOf(client: MatrixClient): string {
  return client.getHomeserverUrl().replace(/\/+$/, '');
}

async function putOrThrow(url: string, init: RequestInit): Promise<void> {
  const resp = await fetch(url, init);
  if (!resp.ok) {
    const err = (await resp.json().catch(() => ({}))) as { error?: string };
    throw new Error(err.error || `Push rule update failed (${resp.status}).`);
  }
}

async function deleteIgnoringNotFound(url: string, headers: HeadersInit): Promise<void> {
  const resp = await fetch(url, { method: 'DELETE', headers });
  if (!resp.ok && resp.status !== 404) {
    const err = (await resp.json().catch(() => ({}))) as { error?: string };
    throw new Error(err.error || `Push rule delete failed (${resp.status}).`);
  }
}

export async function fetchPushRules(client: MatrixClient): Promise<PushRulesDocument> {
  const resp = await fetch(`${baseUrlOf(client)}/_matrix/client/v3/pushrules/`, {
    headers: authHeaders(client),
  });
  if (!resp.ok) {
    throw new Error(`Could not load notification rules (${resp.status}).`);
  }
  return (await resp.json()) as PushRulesDocument;
}

export async function setGlobalNotificationDefault(
  client: MatrixClient,
  target: 'directChats' | 'groupChats',
  choice: NotificationDefaultChoice,
): Promise<void> {
  const ruleIds =
    target === 'directChats'
      ? ['.m.rule.room_one_to_one', '.m.rule.encrypted_room_one_to_one']
      : ['.m.rule.message', '.m.rule.encrypted'];
  const actions = choice === 'allMessages' ? NOTIFY_ACTIONS : SILENT_ACTIONS;
  const base = baseUrlOf(client);
  const headers = authHeaders(client, true);

  for (const ruleId of ruleIds) {
    await putOrThrow(
      `${base}/_matrix/client/v3/pushrules/global/underride/${encodeURIComponent(ruleId)}/actions`,
      { method: 'PUT', headers, body: JSON.stringify({ actions }) },
    );
  }
}

export async function setGlobalMentionRule(
  client: MatrixClient,
  target: 'userMentions' | 'roomMentions',
  enabled: boolean,
): Promise<void> {
  const ruleId = target === 'userMentions' ? '.m.rule.is_user_mention' : '.m.rule.is_room_mention';
  await putOrThrow(
    `${baseUrlOf(client)}/_matrix/client/v3/pushrules/global/override/${encodeURIComponent(ruleId)}/enabled`,
    { method: 'PUT', headers: authHeaders(client, true), body: JSON.stringify({ enabled }) },
  );
}

/**
 * Sets a per-room push rule mode per Matrix Spec §13.14:
 * - `default`: remove any room override and room rule
 * - `allMessages`: remove override rule; put `global/room/{roomId}` with notify actions
 * - `mentionsOnly`: remove override rule; put `global/room/{roomId}` with empty actions
 * - `mute`: remove room rule; put `global/override/{roomId}` matching `room_id` with empty actions
 */
export async function setRoomNotificationMode(
  client: MatrixClient,
  roomId: string,
  mode: RoomNotificationMode,
): Promise<void> {
  const base = baseUrlOf(client);
  const encoded = encodeURIComponent(roomId);
  const overrideUrl = `${base}/_matrix/client/v3/pushrules/global/override/${encoded}`;
  const roomUrl = `${base}/_matrix/client/v3/pushrules/global/room/${encoded}`;
  const headers = authHeaders(client);
  const jsonHeaders = authHeaders(client, true);

  if (mode === 'default') {
    await deleteIgnoringNotFound(overrideUrl, headers);
    await deleteIgnoringNotFound(roomUrl, headers);
    return;
  }

  if (mode === 'mute') {
    await deleteIgnoringNotFound(roomUrl, headers);
    await putOrThrow(overrideUrl, {
      method: 'PUT',
      headers: jsonHeaders,
      body: JSON.stringify({
        actions: SILENT_ACTIONS,
        conditions: [{ kind: 'event_match', key: 'room_id', pattern: roomId }],
      }),
    });
    return;
  }

  await deleteIgnoringNotFound(overrideUrl, headers);
  await putOrThrow(roomUrl, {
    method: 'PUT',
    headers: jsonHeaders,
    body: JSON.stringify({
      actions: mode === 'allMessages' ? NOTIFY_ACTIONS : SILENT_ACTIONS,
    }),
  });
}
