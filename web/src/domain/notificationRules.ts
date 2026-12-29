/**
 * Pure parsers for Matrix Push Rules (`GET /_matrix/client/v3/pushrules/`),
 * covering global Direct/Group defaults, mention rules, and per-room modes per Matrix Spec §13.14.
 */

export type NotificationDefaultChoice = 'allMessages' | 'mentionsAndKeywords';
export type RoomNotificationMode = 'default' | 'allMessages' | 'mentionsOnly' | 'mute';

export interface PushRuleEntry {
  rule_id: string;
  enabled?: boolean;
  actions?: unknown[];
  pattern?: string;
  default?: boolean;
}

export interface PushRulesDocument {
  global?: {
    override?: PushRuleEntry[];
    room?: PushRuleEntry[];
    underride?: PushRuleEntry[];
    content?: PushRuleEntry[];
  };
}

export interface GlobalNotificationDefaults {
  directChats: NotificationDefaultChoice | null;
  groupChats: NotificationDefaultChoice | null;
  userMentions: boolean | null;
  roomMentions: boolean | null;
}

function isNotifyAction(actions: unknown[] | undefined): boolean {
  if (!Array.isArray(actions)) return false;
  return actions.includes('notify');
}

function isSilentAction(actions: unknown[] | undefined): boolean {
  if (!Array.isArray(actions)) return false;
  return actions.length === 0 || (actions.length === 1 && actions[0] === 'dont_notify');
}

function pairedUnderrideChoice(rules: PushRuleEntry[] | undefined, ids: [string, string]): NotificationDefaultChoice | null {
  if (!Array.isArray(rules)) return null;
  const r1 = rules.find((r) => r.rule_id === ids[0]);
  const r2 = rules.find((r) => r.rule_id === ids[1]);
  const present = [r1, r2].filter((r): r is PushRuleEntry => Boolean(r));
  if (present.length === 0) return null;
  const allNotify = present.every((r) => r.enabled !== false && isNotifyAction(r.actions));
  if (allNotify) return 'allMessages';
  const allSilent = present.every((r) => r.enabled === false || isSilentAction(r.actions));
  if (allSilent) return 'mentionsAndKeywords';
  return null;
}

export function parseGlobalNotificationDefaults(doc: PushRulesDocument | null | undefined): GlobalNotificationDefaults {
  const underride = doc?.global?.underride;
  const override = doc?.global?.override;
  const userRule = override?.find((r) => r.rule_id === '.m.rule.is_user_mention');
  const roomRule = override?.find((r) => r.rule_id === '.m.rule.is_room_mention');

  return {
    directChats: pairedUnderrideChoice(underride, ['.m.rule.room_one_to_one', '.m.rule.encrypted_room_one_to_one']),
    groupChats: pairedUnderrideChoice(underride, ['.m.rule.message', '.m.rule.encrypted']),
    userMentions: userRule ? userRule.enabled !== false : null,
    roomMentions: roomRule ? roomRule.enabled !== false : null,
  };
}

export function parseRoomNotificationMode(
  doc: PushRulesDocument | null | undefined,
  roomId: string,
): RoomNotificationMode {
  const overrideRule = doc?.global?.override?.find((r) => r.rule_id === roomId && r.enabled !== false);
  if (overrideRule && isSilentAction(overrideRule.actions)) return 'mute';

  const roomRule = doc?.global?.room?.find((r) => r.rule_id === roomId && r.enabled !== false);
  if (roomRule) {
    if (isNotifyAction(roomRule.actions)) return 'allMessages';
    if (isSilentAction(roomRule.actions)) return 'mentionsOnly';
  }
  return 'default';
}
