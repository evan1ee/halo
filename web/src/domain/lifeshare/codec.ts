/**
 * LifeShare codec — Wire-compatible with HaloDomain/LifeShare (ADR-0029).
 * Supports `one.mbm.halo.life.{sleep, activity, workout, recap}` immutable snapshots.
 */

export const LIFESHARE_CONTENT_KEY = 'one.mbm.halo.life';
export const LIFESHARE_SCHEMA_VERSION = 1;
export const LIFESHARE_MAX_CONTENT_BYTES = 16 * 1024;
export const LIFESHARE_MAX_STAGE_SEGMENTS = 240;
export const LIFESHARE_MAX_RECAP_WORKOUTS = 8;
export const LIFESHARE_MAX_PLACE_LENGTH = 60;

export const LIFESHARE_MSGTYPES = {
  sleep: 'one.mbm.halo.life.sleep',
  activity: 'one.mbm.halo.life.activity',
  workout: 'one.mbm.halo.life.workout',
  recap: 'one.mbm.halo.life.recap',
} as const;

export type LifeShareSignal = keyof typeof LIFESHARE_MSGTYPES;

export type SleepStage = 'in_bed' | 'awake' | 'core' | 'deep' | 'rem' | 'unspecified';

export interface LifeShareSleepStageSegment {
  stage: SleepStage;
  offsetMin: number;
  durationMin: number;
}

export interface LifeShareSleepScore {
  value: number;
  source: 'apple_health' | 'halo';
  durationPts?: number;
  bedtimePts?: number;
  interruptionsPts?: number;
}

export interface LifeShareSleep {
  start: string;
  end: string;
  asleepMin: number;
  inBedMin?: number;
  awakeMin?: number;
  deepMin?: number;
  remMin?: number;
  coreMin?: number;
  unspecifiedMin?: number;
  stages?: LifeShareSleepStageSegment[];
  score?: LifeShareSleepScore;
}

export interface LifeShareActivityGoals {
  activeKcal?: number;
  exerciseMin?: number;
  standH?: number;
}

export interface LifeShareActivity {
  start: string;
  end: string;
  steps?: number;
  distanceM?: number;
  activeKcal?: number;
  exerciseMin?: number;
  standH?: number;
  goals?: LifeShareActivityGoals;
}

export interface LifeShareWorkout {
  type: string;
  start: string;
  end: string;
  durationS: number;
  distanceM?: number;
  activeKcal?: number;
  avgHrBpm?: number;
}

export interface LifeShareSnapshot {
  signal: LifeShareSignal;
  snapshotId: string;
  revision: number;
  createdAt: string;
  timezone: string;
  day: string;
  sleep?: LifeShareSleep;
  activity?: LifeShareActivity;
  workout?: LifeShareWorkout;
  recap?: {
    sleep?: LifeShareSleep;
    activity?: LifeShareActivity;
    workouts?: LifeShareWorkout[];
    place?: string;
  };
}

export type LifeShareDecodeResult =
  | { kind: 'snapshot'; snapshot: LifeShareSnapshot }
  | { kind: 'newerVersion'; version: number }
  | { kind: 'invalid' };

const SLEEP_STAGES = new Set<SleepStage>(['in_bed', 'awake', 'core', 'deep', 'rem', 'unspecified']);
const DAY_REGEX = /^\d{4}-\d{2}-\d{2}$/;
const SIGNAL_PREFIXES: Record<LifeShareSignal, string[]> = {
  sleep: ['sleep', 'slp'],
  activity: ['activity', 'act'],
  workout: ['workout', 'wkt'],
  recap: ['recap', 'rcp'],
};

export function isLifeShareMsgtype(msgtype: unknown): msgtype is string {
  return (
    typeof msgtype === 'string' &&
    (Object.values(LIFESHARE_MSGTYPES) as string[]).includes(msgtype)
  );
}

function asIntInRange(value: unknown, min: number, max: number): number | null {
  if (typeof value !== 'number' || !Number.isFinite(value) || !Number.isInteger(value)) return null;
  if (value < min || value > max) return null;
  return value;
}

function optionalInt(
  obj: Record<string, unknown>,
  key: string,
  min: number,
  max: number,
): { ok: true; value: number | undefined } | { ok: false } {
  if (obj[key] === undefined || obj[key] === null) return { ok: true, value: undefined };
  const val = asIntInRange(obj[key], min, max);
  return val === null ? { ok: false } : { ok: true, value: val };
}

function parseIsoMs(raw: unknown): number | null {
  if (typeof raw !== 'string' || raw.length === 0 || raw.length > 40) return null;
  const ms = Date.parse(raw);
  return Number.isFinite(ms) ? ms : null;
}

function matchesSnapshotSignal(snapshotId: string, signal: LifeShareSignal): boolean {
  if (!snapshotId || snapshotId.length > 128) return false;
  const prefixes = SIGNAL_PREFIXES[signal];
  // Accept explicit `<signal>:...` / `<signal>_...` / `<signal>-...` prefixes or legacy opaque IDs only when they don't belong to a different signal.
  for (const [otherSignal, otherPrefixes] of Object.entries(SIGNAL_PREFIXES)) {
    if (otherSignal === signal) continue;
    for (const p of otherPrefixes) {
      if (snapshotId.startsWith(`${p}:`) || snapshotId.startsWith(`${p}_`) || snapshotId.startsWith(`${p}-`)) {
        return false;
      }
    }
  }
  return prefixes.some(
    (p) => snapshotId.startsWith(`${p}:`) || snapshotId.startsWith(`${p}_`) || snapshotId.startsWith(`${p}-`),
  ) || !snapshotId.includes(':');
}

function parseScore(raw: unknown): LifeShareSleepScore | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const s = raw as Record<string, unknown>;
  const value = asIntInRange(s.value, 0, 100);
  if (value === null) return null;
  if (s.source === 'apple_health') {
    if (s.duration_pts !== undefined || s.bedtime_pts !== undefined || s.interruptions_pts !== undefined) {
      return null;
    }
    return { value, source: 'apple_health' };
  }
  if (s.source === 'halo') {
    const durationPts = asIntInRange(s.duration_pts, 0, 50);
    const bedtimePts = asIntInRange(s.bedtime_pts, 0, 30);
    const interruptionsPts = asIntInRange(s.interruptions_pts, 0, 20);
    if (durationPts === null || bedtimePts === null || interruptionsPts === null) return null;
    if (durationPts + bedtimePts + interruptionsPts !== value) return null;
    return { value, source: 'halo', durationPts, bedtimePts, interruptionsPts };
  }
  return null;
}

function parseSleep(raw: unknown, allowStages: boolean): LifeShareSleep | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const r = raw as Record<string, unknown>;
  const startMs = parseIsoMs(r.start);
  const endMs = parseIsoMs(r.end);
  if (startMs === null || endMs === null || startMs >= endMs) return undefined;
  const spanMin = Math.round((endMs - startMs) / 60_000);
  if (endMs - startMs > 24 * 3_600_000) return undefined;

  const asleepMin = asIntInRange(r.asleep_min, 0, 1_440);
  if (asleepMin === null || asleepMin > spanMin + 1) return undefined;

  const inBed = optionalInt(r, 'in_bed_min', 0, 1_440);
  const awake = optionalInt(r, 'awake_min', 0, 1_440);
  const deep = optionalInt(r, 'deep_min', 0, 1_440);
  const rem = optionalInt(r, 'rem_min', 0, 1_440);
  const core = optionalInt(r, 'core_min', 0, 1_440);
  const unspecified = optionalInt(r, 'unspecified_min', 0, 1_440);
  if (!inBed.ok || !awake.ok || !deep.ok || !rem.ok || !core.ok || !unspecified.ok) return undefined;

  const stageSum = (deep.value ?? 0) + (rem.value ?? 0) + (core.value ?? 0) + (unspecified.value ?? 0);
  if (stageSum > asleepMin + 4) return undefined;

  let stages: LifeShareSleepStageSegment[] | undefined;
  if (allowStages && r.stages !== undefined) {
    if (!Array.isArray(r.stages) || r.stages.length > LIFESHARE_MAX_STAGE_SEGMENTS) return undefined;
    const parsed: LifeShareSleepStageSegment[] = [];
    let cursor = 0;
    for (const item of r.stages) {
      if (!item || typeof item !== 'object' || Array.isArray(item)) return undefined;
      const seg = item as Record<string, unknown>;
      const stage = seg.stage as SleepStage;
      const offsetMin = asIntInRange(seg.offset_min, 0, 1_440);
      const durationMin = asIntInRange(seg.duration_min, 1, 1_440);
      if (!SLEEP_STAGES.has(stage) || offsetMin === null || durationMin === null) return undefined;
      if (offsetMin < cursor || offsetMin + durationMin > spanMin + 1) return undefined;
      cursor = offsetMin + durationMin;
      parsed.push({ stage, offsetMin, durationMin });
    }
    if (parsed.length > 0) stages = parsed;
  }

  let score: LifeShareSleepScore | undefined;
  if (r.score !== undefined) {
    const parsedScore = parseScore(r.score);
    if (!parsedScore) return undefined;
    score = parsedScore;
  }

  return {
    start: r.start as string,
    end: r.end as string,
    asleepMin,
    inBedMin: inBed.value,
    awakeMin: awake.value,
    deepMin: deep.value,
    remMin: rem.value,
    coreMin: core.value,
    unspecifiedMin: unspecified.value,
    stages,
    score,
  };
}

function parseActivity(raw: unknown): LifeShareActivity | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const r = raw as Record<string, unknown>;
  const startMs = parseIsoMs(r.start);
  const endMs = parseIsoMs(r.end);
  if (startMs === null || endMs === null || startMs > endMs || endMs - startMs > 25 * 3_600_000) {
    return undefined;
  }

  const steps = optionalInt(r, 'steps', 0, 300_000);
  const distanceM = optionalInt(r, 'distance_m', 0, 500_000);
  const activeKcal = optionalInt(r, 'active_kcal', 0, 20_000);
  const exerciseMin = optionalInt(r, 'exercise_min', 0, 1_440);
  const standH = optionalInt(r, 'stand_h', 0, 24);
  if (!steps.ok || !distanceM.ok || !activeKcal.ok || !exerciseMin.ok || !standH.ok) return undefined;

  let goals: LifeShareActivityGoals | undefined;
  if (r.goals !== undefined) {
    if (!r.goals || typeof r.goals !== 'object' || Array.isArray(r.goals)) return undefined;
    const g = r.goals as Record<string, unknown>;
    const gMove = optionalInt(g, 'active_kcal', 0, 20_000);
    const gEx = optionalInt(g, 'exercise_min', 0, 1_440);
    const gStand = optionalInt(g, 'stand_h', 0, 24);
    if (!gMove.ok || !gEx.ok || !gStand.ok) return undefined;
    if (gMove.value !== undefined || gEx.value !== undefined || gStand.value !== undefined) {
      goals = {
        activeKcal: gMove.value,
        exerciseMin: gEx.value,
        standH: gStand.value,
      };
    }
  }

  if (
    steps.value === undefined &&
    distanceM.value === undefined &&
    activeKcal.value === undefined &&
    exerciseMin.value === undefined &&
    standH.value === undefined
  ) {
    return undefined;
  }

  return {
    start: r.start as string,
    end: r.end as string,
    steps: steps.value,
    distanceM: distanceM.value,
    activeKcal: activeKcal.value,
    exerciseMin: exerciseMin.value,
    standH: standH.value,
    goals,
  };
}

function parseWorkout(raw: unknown): LifeShareWorkout | undefined {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const r = raw as Record<string, unknown>;
  if (typeof r.type !== 'string' || r.type.length < 1 || r.type.length > 40) return undefined;
  const startMs = parseIsoMs(r.start);
  const endMs = parseIsoMs(r.end);
  if (startMs === null || endMs === null || startMs >= endMs || endMs - startMs > 48 * 3_600_000) {
    return undefined;
  }
  const durationS = asIntInRange(r.duration_s, 1, 48 * 3_600);
  if (durationS === null || durationS > (endMs - startMs) / 1000 + 60) return undefined;

  const distanceM = optionalInt(r, 'distance_m', 0, 1_000_000);
  const activeKcal = optionalInt(r, 'active_kcal', 0, 20_000);
  const avgHrBpm = optionalInt(r, 'avg_hr_bpm', 20, 250);
  if (!distanceM.ok || !activeKcal.ok || !avgHrBpm.ok) return undefined;

  return {
    type: r.type,
    start: r.start as string,
    end: r.end as string,
    durationS,
    distanceM: distanceM.value,
    activeKcal: activeKcal.value,
    avgHrBpm: avgHrBpm.value,
  };
}

function contentByteLength(content: Record<string, unknown>): number {
  try {
    return new TextEncoder().encode(JSON.stringify(content)).length;
  } catch {
    return Infinity;
  }
}

export function decodeLifeShareResult(content: Record<string, unknown>): LifeShareDecodeResult {
  const rel = content['m.relates_to'] as Record<string, unknown> | undefined;
  if (rel?.rel_type === 'm.replace') return { kind: 'invalid' };

  const msgtype = content.msgtype;
  if (!isLifeShareMsgtype(msgtype)) return { kind: 'invalid' };
  if (contentByteLength(content) > LIFESHARE_MAX_CONTENT_BYTES) return { kind: 'invalid' };

  const signal = msgtype.replace('one.mbm.halo.life.', '') as LifeShareSignal;
  const life = content[LIFESHARE_CONTENT_KEY] as Record<string, unknown> | undefined;
  if (!life || typeof life !== 'object' || Array.isArray(life)) return { kind: 'invalid' };

  const version = asIntInRange(life.v, 1, 1000);
  if (version === null) return { kind: 'invalid' };
  if (version > LIFESHARE_SCHEMA_VERSION) return { kind: 'newerVersion', version };

  const snapshotId = typeof life.snapshot_id === 'string' ? life.snapshot_id : '';
  const revision = asIntInRange(life.revision, 1, 1_000);
  const createdAt = typeof life.created_at === 'string' && parseIsoMs(life.created_at) !== null ? life.created_at : '';
  const timezone = typeof life.timezone === 'string' ? life.timezone : '';
  const day = typeof life.day === 'string' && DAY_REGEX.test(life.day) ? life.day : '';
  if (
    !matchesSnapshotSignal(snapshotId, signal) ||
    revision === null ||
    !createdAt ||
    timezone.length < 1 ||
    timezone.length > 64 ||
    !day
  ) {
    return { kind: 'invalid' };
  }

  if (signal === 'sleep') {
    const sleep = parseSleep(life.sleep, true);
    return sleep
      ? { kind: 'snapshot', snapshot: { signal, snapshotId, revision, createdAt, timezone, day, sleep } }
      : { kind: 'invalid' };
  }
  if (signal === 'activity') {
    const activity = parseActivity(life.activity);
    return activity
      ? { kind: 'snapshot', snapshot: { signal, snapshotId, revision, createdAt, timezone, day, activity } }
      : { kind: 'invalid' };
  }
  if (signal === 'workout') {
    const workout = parseWorkout(life.workout);
    return workout
      ? { kind: 'snapshot', snapshot: { signal, snapshotId, revision, createdAt, timezone, day, workout } }
      : { kind: 'invalid' };
  }
  if (signal === 'recap') {
    const r = life.recap as Record<string, unknown> | undefined;
    if (!r || typeof r !== 'object' || Array.isArray(r)) return { kind: 'invalid' };
    const sleep = r.sleep !== undefined ? parseSleep(r.sleep, false) : undefined;
    if (r.sleep !== undefined && !sleep) return { kind: 'invalid' };
    const activity = r.activity !== undefined ? parseActivity(r.activity) : undefined;
    if (r.activity !== undefined && !activity) return { kind: 'invalid' };
    let workouts: LifeShareWorkout[] | undefined;
    if (r.workouts !== undefined) {
      if (!Array.isArray(r.workouts) || r.workouts.length > LIFESHARE_MAX_RECAP_WORKOUTS) {
        return { kind: 'invalid' };
      }
      workouts = [];
      for (const w of r.workouts) {
        const parsed = parseWorkout(w);
        if (!parsed) return { kind: 'invalid' };
        workouts.push(parsed);
      }
    }
    if (r.place !== undefined && (typeof r.place !== 'string' || r.place.length > LIFESHARE_MAX_PLACE_LENGTH)) {
      return { kind: 'invalid' };
    }
    const place = typeof r.place === 'string' ? r.place : undefined;
    if (!sleep && !activity && (!workouts || workouts.length === 0)) return { kind: 'invalid' };
    return {
      kind: 'snapshot',
      snapshot: { signal, snapshotId, revision, createdAt, timezone, day, recap: { sleep, activity, workouts, place } },
    };
  }
  return { kind: 'invalid' };
}

export function decodeLifeShare(content: Record<string, unknown>): LifeShareSnapshot | null {
  const result = decodeLifeShareResult(content);
  return result.kind === 'snapshot' ? result.snapshot : null;
}

/**
 * Returns the set of event IDs whose snapshot revision has been superseded by a newer revision
 * with the same `(sender, snapshotId)` (matching iOS `LifeRevisionIndex`).
 */
export function findSupersededLifeShareEventIds(
  items: ReadonlyArray<{ eventId: string; sender: string; snapshot: Pick<LifeShareSnapshot, 'snapshotId' | 'revision'> }>,
): Set<string> {
  const newestByKey = new Map<string, number>();
  for (const item of items) {
    const key = `${item.sender}::${item.snapshot.snapshotId}`;
    const prev = newestByKey.get(key) ?? 0;
    if (item.snapshot.revision > prev) newestByKey.set(key, item.snapshot.revision);
  }
  const superseded = new Set<string>();
  for (const item of items) {
    const key = `${item.sender}::${item.snapshot.snapshotId}`;
    if (item.snapshot.revision < (newestByKey.get(key) ?? 0)) {
      superseded.add(item.eventId);
    }
  }
  return superseded;
}
