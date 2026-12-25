/**
 * How sure this device is of who sent an event, the same as iOS `EventOrigin`.
 * - `proven`: it was encrypted on a device its sender's identity has signed.
 * - `clear`: it was sent in a room that isn't encrypted, where the homeserver's word is all there is.
 * - `unproven`: anyone with the room's keys, or the homeserver, could have made it.
 */
export type EventOrigin = 'proven' | 'clear' | 'unproven';

/** Whether an event may change anything under its sender's name. */
export const counts = (origin: EventOrigin): boolean => origin !== 'unproven';

export const NOT_VERIFIED_TEXT =
  'Verify this device first. Until then nobody can tell that what it sends comes from you.';

/** Under the text of a message whose sender can't be told, the same as in Halo for iOS. */
export const UNPROVEN_TEXT = "Can't be verified: it may not come from this person.";
