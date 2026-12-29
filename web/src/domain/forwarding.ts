/**
 * Message selection & forwarding policy (matching iOS `MessageSelection.swift` & `Forwarding.swift`).
 */

export const MESSAGE_SELECTION_LIMIT = 50;

export interface ForwardTargetCheck {
  roomId: string;
  isEncrypted: boolean;
}

export function willDowngradeEncryption(
  sourceIsEncrypted: boolean,
  targets: readonly ForwardTargetCheck[],
): boolean {
  if (!sourceIsEncrypted) return false;
  return targets.some((t) => !t.isEncrypted);
}

export function canDeleteSelection(
  items: ReadonlyArray<{ isOwn: boolean }>,
  perms: { canRedactOwn: boolean; canRedactOther: boolean },
): boolean {
  if (items.length === 0) return false;
  return items.every((item) => (item.isOwn ? perms.canRedactOwn : perms.canRedactOther));
}
