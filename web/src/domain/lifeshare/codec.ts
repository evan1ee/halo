/**
 * LifeShare codec — Wire-compatible with HaloDomain/LifeShare (ADR-0029).
 * Supports `one.mbm.halo.life.{sleep, activity, workout, recap}` immutable snapshots.
 */

export const LIFESHARE_CONTENT_KEY = 'one.mbm.halo.life';
export const LIFESHARE_MSGTYPES = {
  sleep: 'one.mbm.halo.life.sleep',
  activity: 'one.mbm.halo.life.activity',
  workout: 'one.mbm.halo.life.workout',
  recap: 'one.mbm.halo.life.recap',
} as const;

export type LifeShareSignal = keyof typeof LIFESHARE_MSGTYPES;

export interface LifeShareSleep {
  start: string;
  end: string;
  asleepMin: number;
  inBedMin?: number;
  awakeMin?: number;
  deepMin?: number;
  remMin?: number;
  coreMin?: number;
  score?: { value: number; source: 'apple_health' | 'halo' };
}

export interface LifeShareActivity {
  start: string;
  end: string;
  steps?: number;
  distanceM?: number;
  activeKcal?: number;
  exerciseMin?: number;
  standH?: number;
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

export function isLifeShareMsgtype(msgtype: unknown): msgtype is string {
  return (
    typeof msgtype === 'string' &&
    (Object.values(LIFESHARE_MSGTYPES) as string[]).includes(msgtype)
  );
}

function parseSleep(raw: unknown): LifeShareSleep | undefined {
  if (!raw || typeof raw !== 'object') return undefined;
  const r = raw as Record<string, unknown>;
  if (typeof r.start !== 'string' || typeof r.end !== 'string' || typeof r.asleep_min !== 'number') {
    return undefined;
  }
  const scoreObj = r.score as Record<string, unknown> | undefined;
  const score =
    scoreObj &&
    typeof scoreObj.value === 'number' &&
    (scoreObj.source === 'apple_health' || scoreObj.source === 'halo')
      ? { value: scoreObj.value, source: scoreObj.source as 'apple_health' | 'halo' }
      : undefined;
  return {
    start: r.start,
    end: r.end,
    asleepMin: r.asleep_min,
    inBedMin: typeof r.in_bed_min === 'number' ? r.in_bed_min : undefined,
    awakeMin: typeof r.awake_min === 'number' ? r.awake_min : undefined,
    deepMin: typeof r.deep_min === 'number' ? r.deep_min : undefined,
    remMin: typeof r.rem_min === 'number' ? r.rem_min : undefined,
    coreMin: typeof r.core_min === 'number' ? r.core_min : undefined,
    score,
  };
}

function parseActivity(raw: unknown): LifeShareActivity | undefined {
  if (!raw || typeof raw !== 'object') return undefined;
  const r = raw as Record<string, unknown>;
  if (typeof r.start !== 'string' || typeof r.end !== 'string') return undefined;
  return {
    start: r.start,
    end: r.end,
    steps: typeof r.steps === 'number' ? r.steps : undefined,
    distanceM: typeof r.distance_m === 'number' ? r.distance_m : undefined,
    activeKcal: typeof r.active_kcal === 'number' ? r.active_kcal : undefined,
    exerciseMin: typeof r.exercise_min === 'number' ? r.exercise_min : undefined,
    standH: typeof r.stand_h === 'number' ? r.stand_h : undefined,
  };
}

function parseWorkout(raw: unknown): LifeShareWorkout | undefined {
  if (!raw || typeof raw !== 'object') return undefined;
  const r = raw as Record<string, unknown>;
  if (
    typeof r.type !== 'string' ||
    typeof r.start !== 'string' ||
    typeof r.end !== 'string' ||
    typeof r.duration_s !== 'number'
  ) {
    return undefined;
  }
  return {
    type: r.type,
    start: r.start,
    end: r.end,
    durationS: r.duration_s,
    distanceM: typeof r.distance_m === 'number' ? r.distance_m : undefined,
    activeKcal: typeof r.active_kcal === 'number' ? r.active_kcal : undefined,
    avgHrBpm: typeof r.avg_hr_bpm === 'number' ? r.avg_hr_bpm : undefined,
  };
}

export function decodeLifeShare(content: Record<string, unknown>): LifeShareSnapshot | null {
  const rel = content['m.relates_to'] as Record<string, unknown> | undefined;
  if (rel?.rel_type === 'm.replace') return null;

  const msgtype = content.msgtype;
  if (!isLifeShareMsgtype(msgtype)) return null;
  const signal = msgtype.replace('one.mbm.halo.life.', '') as LifeShareSignal;

  const life = content[LIFESHARE_CONTENT_KEY] as Record<string, unknown> | undefined;
  if (!life || typeof life !== 'object' || life.v !== 1) return null;

  const snapshotId = typeof life.snapshot_id === 'string' ? life.snapshot_id : '';
  const revision = typeof life.revision === 'number' ? life.revision : 0;
  const createdAt = typeof life.created_at === 'string' ? life.created_at : '';
  const timezone = typeof life.timezone === 'string' ? life.timezone : '';
  const day = typeof life.day === 'string' ? life.day : '';
  if (!snapshotId || revision < 1 || !createdAt || !timezone || !day) return null;

  if (signal === 'sleep') {
    const sleep = parseSleep(life.sleep);
    return sleep ? { signal, snapshotId, revision, createdAt, timezone, day, sleep } : null;
  }
  if (signal === 'activity') {
    const activity = parseActivity(life.activity);
    return activity ? { signal, snapshotId, revision, createdAt, timezone, day, activity } : null;
  }
  if (signal === 'workout') {
    const workout = parseWorkout(life.workout);
    return workout ? { signal, snapshotId, revision, createdAt, timezone, day, workout } : null;
  }
  if (signal === 'recap') {
    const r = life.recap as Record<string, unknown> | undefined;
    if (!r || typeof r !== 'object') return null;
    const sleep = parseSleep(r.sleep);
    const activity = parseActivity(r.activity);
    const workouts = Array.isArray(r.workouts)
      ? r.workouts.map(parseWorkout).filter((w): w is LifeShareWorkout => Boolean(w))
      : undefined;
    const place = typeof r.place === 'string' ? r.place.slice(0, 60) : undefined;
    if (!sleep && !activity && (!workouts || workouts.length === 0)) return null;
    return { signal, snapshotId, revision, createdAt, timezone, day, recap: { sleep, activity, workouts, place } };
  }
  return null;
}
