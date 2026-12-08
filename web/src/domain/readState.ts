/**
 * Read-State Authority & Badge Calculator — Exact port of HaloDomain/ReadState.
 *
 * Invariants (AGENTS.md & docs/matrix/UNREAD_STATE.md):
 * - Single pure, total, deterministic authority for room attention, display counts, and app badge.
 * - `serverZero` may advance `notifiedThroughTs` but NEVER `readPosTs`.
 * - Low-priority (`m.lowpriority`) rooms keep their row indicator but are excluded from app badge totals.
 */

export type NotificationMode = 'allMessages' | 'mentionsAndKeywords' | 'mute';
export type Membership = 'joined' | 'invited' | 'knocked' | 'left' | 'banned';

export interface ServerCounts {
  notification: number;
  highlight: number;
}

export interface SDKCounts {
  unreadMessages: number;
  unreadNotifications: number;
  unreadMentions: number;
}

export interface RoomReadCounts {
  mode: NotificationMode;
  server: ServerCounts;
  sdk: SDKCounts;
  isMarkedUnread: boolean;
}

export interface LatestEventRef {
  timestamp: number; // ms since epoch
  senderIsSelf: boolean;
  isLocal?: boolean;
  eventID?: string;
}

export interface NotifiedRef {
  timestamp: number;
  isMention: boolean;
}

export interface RoomReadInputs {
  roomID: string;
  membership: Membership;
  isEncrypted: boolean;
  counts: RoomReadCounts;
  latestEvent?: LatestEventRef;
  localIntent?: number; // ms since epoch
  receiptReadThrough?: number; // ms since epoch
  localIntentEventID?: string;
  localIntentConfirmed?: boolean;
  ownReceiptEventID?: string;
  unconfirmedNotified?: NotifiedRef[];
  unsyncedCarried?: number;
}

export type DisplayCount =
  | { kind: 'none' }
  | { kind: 'dot' }
  | { kind: 'count'; value: number }
  | { kind: 'mentions'; value: number };

export type Confidence = 'exact' | 'approximate';

export type ReasonCode =
  | 'INVITE'
  | 'INTENT_COVERS'
  | 'OWN_LATEST'
  | 'SERVER_ZERO'
  | 'SDK_STALE'
  | 'SERVER_BLIND'
  | 'SERVER_COUNTS'
  | 'SDK_COUNTS'
  | 'ENC_SERVER_OVERCOUNT'
  | 'ENC_SERVER_ONLY'
  | 'NOTIFIED_UNSYNCED'
  | 'MARKED_UNREAD'
  | 'SDK_UNREAD_AFTER_READ'
  | 'INTENT_STALE'
  | 'CARRIED_UNSYNCED';

export interface RoomReadState {
  roomID: string;
  attention: boolean;
  hasUnread: boolean;
  display: DisplayCount;
  confidence: Confidence;
  badgeCount: number;
  readPosTs?: number;
  notifiedThroughTs?: number;
  reasons: Set<ReasonCode>;
}

function isServerZeroCounts(s: ServerCounts): boolean {
  return s.notification === 0 && s.highlight === 0;
}

function isSdkZeroCounts(s: SDKCounts): boolean {
  return s.unreadMessages === 0 && s.unreadNotifications === 0 && s.unreadMentions === 0;
}

function maxOptional(a?: number, b?: number): number | undefined {
  if (a === undefined) return b;
  if (b === undefined) return a;
  return Math.max(a, b);
}

export const ReadStatePolicy = {
  evaluate(inputs: RoomReadInputs): RoomReadState {
    const reasons = new Set<ReasonCode>();

    // E0: Membership
    if (inputs.membership === 'invited') {
      reasons.add('INVITE');
      return {
        roomID: inputs.roomID,
        attention: true,
        hasUnread: true,
        display: { kind: 'dot' },
        confidence: 'exact',
        badgeCount: 1,
        readPosTs: inputs.localIntent,
        notifiedThroughTs: inputs.localIntent,
        reasons,
      };
    }

    if (inputs.membership !== 'joined') {
      return {
        roomID: inputs.roomID,
        attention: false,
        hasUnread: false,
        display: { kind: 'none' },
        confidence: 'exact',
        badgeCount: 0,
        readPosTs: inputs.localIntent,
        notifiedThroughTs: inputs.localIntent,
        reasons,
      };
    }

    const { mode, server, sdk, isMarkedUnread } = inputs.counts;
    const latest = inputs.latestEvent;
    const unconfirmedNotified = inputs.unconfirmedNotified ?? [];
    const unsyncedCarried = inputs.unsyncedCarried ?? 0;

    // Derived flags
    const serverCanCount = !inputs.isEncrypted || mode === 'allMessages';
    const serverZero = isServerZeroCounts(server) && serverCanCount;

    // Invariant: serverZero advances notifiedThroughTs, NEVER readPosTs.
    const readPosTs = inputs.localIntent;
    const notifiedThroughTs = maxOptional(
      inputs.localIntent,
      serverZero ? latest?.timestamp : undefined,
    );

    let intentCovers = false;
    if (inputs.localIntent !== undefined && latest !== undefined) {
      if (inputs.localIntentEventID && latest.eventID) {
        intentCovers = inputs.localIntentEventID === latest.eventID;
      } else {
        intentCovers = latest.timestamp <= inputs.localIntent;
      }
    }

    const ownLatest = Boolean(latest?.senderIsSelf) && unconfirmedNotified.length === 0;

    const sdkCountsAfterRead =
      !isSdkZeroCounts(sdk) &&
      ((intentCovers &&
        inputs.receiptReadThrough !== undefined &&
        inputs.localIntent !== undefined &&
        inputs.localIntent <= inputs.receiptReadThrough) ||
        (ownLatest &&
          latest !== undefined &&
          !latest.isLocal &&
          (inputs.localIntent === undefined ||
            Boolean(inputs.localIntentConfirmed) ||
            inputs.localIntent <=
              Math.max(latest.timestamp, inputs.receiptReadThrough ?? latest.timestamp))));

    if (sdkCountsAfterRead) {
      reasons.add('SDK_UNREAD_AFTER_READ');
    }

    const intentContradicted =
      intentCovers &&
      Boolean(inputs.localIntentConfirmed) &&
      (!isSdkZeroCounts(sdk) || (serverCanCount && !isServerZeroCounts(server)));

    if (intentContradicted && !sdkCountsAfterRead) {
      reasons.add('INTENT_STALE');
    }

    let notify = 0;
    let highlight = 0;
    let hasUnread: boolean;
    let confidence: Confidence = 'exact';

    // Primary count branch (mutually exclusive)
    if ((intentCovers || ownLatest) && !sdkCountsAfterRead && !intentContradicted) {
      // E1 / E1b
      notify = 0;
      highlight = 0;
      hasUnread = false;
      reasons.add(intentCovers ? 'INTENT_COVERS' : 'OWN_LATEST');
    } else if (serverZero) {
      // E2
      reasons.add('SERVER_ZERO');
      if (sdk.unreadMessages > 0) {
        reasons.add('SDK_STALE');
      }
      hasUnread = mode === 'allMessages' ? false : sdk.unreadMessages > 0;
    } else if (!inputs.isEncrypted) {
      // E3a: Unencrypted
      notify = server.notification;
      highlight = server.highlight;
      reasons.add('SERVER_COUNTS');
      hasUnread = sdk.unreadMessages > 0 || notify > 0;
    } else {
      // E3b / E3c: Encrypted
      let serverBlind = false;
      if (isServerZeroCounts(server) && !serverCanCount) {
        serverBlind = true;
        reasons.add('SERVER_BLIND');
      }

      if (!isSdkZeroCounts(sdk)) {
        notify = sdk.unreadNotifications;
        highlight = sdk.unreadMentions;
        reasons.add('SDK_COUNTS');
        if (serverCanCount && server.notification > sdk.unreadNotifications) {
          confidence = 'approximate';
          reasons.add('ENC_SERVER_OVERCOUNT');
        }
        if (serverBlind && sdk.unreadMentions > 0) {
          confidence = 'approximate';
        }
      } else if (server.notification > 0 || server.highlight > 0) {
        reasons.add('ENC_SERVER_ONLY');
        notify = 0;
        highlight = 0;
      }

      hasUnread = sdk.unreadMessages > 0 || notify > 0;
    }

    // Additive rules
    // E4: Unconfirmed notified
    if (unconfirmedNotified.length > 0) {
      notify += unconfirmedNotified.length;
      highlight += unconfirmedNotified.filter((n) => n.isMention).length;
      reasons.add('NOTIFIED_UNSYNCED');
      hasUnread = true;
    }

    // E5: Marked unread
    if (isMarkedUnread) {
      reasons.add('MARKED_UNREAD');
      hasUnread = true;
    }

    // E6: Carried unsynced
    if (unsyncedCarried > 0) {
      if (mode === 'allMessages' && unsyncedCarried > Math.max(notify, highlight)) {
        notify = unsyncedCarried;
        reasons.add('CARRIED_UNSYNCED');
        hasUnread = true;
      } else if (mode === 'mentionsAndKeywords' && unsyncedCarried > highlight) {
        highlight = unsyncedCarried;
        notify = Math.max(notify, highlight);
        reasons.add('CARRIED_UNSYNCED');
        hasUnread = true;
      }
    }

    if (highlight > 0) {
      hasUnread = true;
    }

    // Mode projection
    let attention: boolean;
    let badgeCount: number;

    if (mode === 'allMessages') {
      attention = notify > 0 || highlight > 0 || isMarkedUnread;
      badgeCount = attention ? Math.max(notify, highlight, 1) : 0;
    } else if (mode === 'mentionsAndKeywords') {
      attention = highlight > 0 || isMarkedUnread;
      badgeCount = attention ? Math.max(highlight, 1) : 0;
    } else {
      attention = isMarkedUnread;
      badgeCount = attention ? 1 : 0;
    }

    // Display projection
    let display: DisplayCount;
    if (!attention) {
      display = { kind: 'none' };
    } else if (highlight > 0) {
      display = { kind: 'mentions', value: highlight };
    } else if (confidence === 'exact' && notify > 0) {
      display = { kind: 'count', value: notify };
    } else {
      display = { kind: 'dot' };
    }

    return {
      roomID: inputs.roomID,
      attention,
      hasUnread,
      display,
      confidence,
      badgeCount,
      readPosTs,
      notifiedThroughTs,
      reasons,
    };
  },
};

export const BadgeCalculator = {
  roomCount(state: RoomReadState): number {
    return state.attention ? Math.max(state.badgeCount, 1) : 0;
  },

  badge(states: Iterable<RoomReadState>): number {
    let total = 0;
    for (const s of states) {
      total += this.roomCount(s);
    }
    return total;
  },

  attentionCounts(params: {
    evaluated: Map<string, RoomReadState>;
    unlistedRecords?: string[];
    carried?: Map<string, number>;
    excluded?: Set<string>;
    lowPriority?: Set<string>;
  }): Map<string, number> {
    const counts = new Map<string, number>();

    for (const [roomID, state] of params.evaluated) {
      if (state.attention) {
        counts.set(roomID, this.roomCount(state));
      }
    }

    for (const roomID of params.unlistedRecords ?? []) {
      if (!params.evaluated.has(roomID)) {
        counts.set(roomID, (counts.get(roomID) ?? 0) + 1);
      }
    }

    for (const [roomID, count] of params.carried ?? []) {
      if (count > 0) {
        counts.set(roomID, Math.max(counts.get(roomID) ?? 0, count));
      }
    }

    for (const roomID of params.excluded ?? []) {
      counts.delete(roomID);
    }
    for (const roomID of params.lowPriority ?? []) {
      counts.delete(roomID);
    }

    return counts;
  },

  totalFromMap(counts: Map<string, number>): number {
    let sum = 0;
    for (const v of counts.values()) sum += v;
    return sum;
  },
};
