import type { Cue, CueKind, EffectScript, HapticEvent } from './effectScript';

export const HAPTIC_SPACING_SEC = 0.08;
export const HAPTIC_FAST_SPACING_SEC = 0.045;
export const HAPTIC_MAX_TAPS = 28;

export interface HapticPulse {
  time: number;
  durationMs: number;
  intensity: number;
}

function pulseDurationMs(kind: CueKind, intensity: number): number | null {
  switch (kind) {
    case 'boom':
      return Math.round(35 + 35 * intensity);
    case 'bang':
      return Math.round(45 + 30 * intensity);
    case 'pop':
      return Math.round(12 + 12 * intensity);
    case 'cannon':
      return Math.round(28 + 22 * intensity);
    case 'heartbeat':
      return Math.round(24 + 18 * intensity);
    case 'swoosh':
      return Math.round(10 + 10 * intensity);
    case 'squeeze':
      return Math.round(65 + 45 * intensity);
    case 'thunder':
      return Math.round(55 + 45 * intensity);
    case 'zap':
      return Math.round(18 + 18 * intensity);
    case 'clap':
      return Math.round(18 + 16 * intensity);
    case 'boing':
      return Math.round(16 + 14 * intensity);
    case 'fanfare':
      return Math.round(30 + 25 * intensity);
    case 'clink':
      return Math.round(10 + 10 * intensity);
    case 'drumroll':
      return Math.round(24 + 26 * intensity);
    case 'arcade':
      return Math.round(16 + 14 * intensity);
    case 'bell':
      return Math.round(26 + 20 * intensity);
    case 'fire':
      return Math.round(24 + 22 * intensity);
    case 'ice':
      return Math.round(14 + 14 * intensity);
    case 'vortex':
      return Math.round(55 + 40 * intensity);
    case 'applause':
      return Math.round(22 + 20 * intensity);
    case 'bubblePop':
      return Math.round(10 + 8 * intensity);
    case 'sparklePing':
      return Math.round(8 + 8 * intensity);
    case 'honk':
      return Math.round(22 + 18 * intensity);
    case 'glitch':
      return Math.round(14 + 12 * intensity);
    case 'gong':
      return Math.round(48 + 32 * intensity);
    case 'bassDrop':
      return Math.round(55 + 40 * intensity);
    case 'kissPop':
      return Math.round(12 + 10 * intensity);
    case 'snip':
      return Math.round(14 + 12 * intensity);
    case 'lockClick':
      return Math.round(20 + 16 * intensity);
    case 'steamHiss':
      return Math.round(26 + 20 * intensity);
    case 'corkPop':
      return Math.round(22 + 18 * intensity);
    case 'laughChime':
      return Math.round(14 + 10 * intensity);
    case 'roar':
      return Math.round(58 + 42 * intensity);
    case 'discoBeat':
      return Math.round(22 + 18 * intensity);
    case 'cameraSnap':
      return Math.round(14 + 12 * intensity);
    case 'launch':
    case 'whistle':
    case 'crackle':
    case 'chime':
    case 'shimmer':
    case 'breeze':
    case 'fizz':
    case 'rain':
    case 'lullaby':
    case 'siren':
    case 'harp':
    case 'splash':
    case 'windChime':
    case 'notePluck':
    case 'padSwell':
    case 'flutter':
    case 'crystalChoir':
      return null;
  }
}

/**
 * Converts explicit haptic events + cue-derived tactile beats into spaced tactile pulses matching iOS `EffectHapticsEngine`.
 */
export function buildHapticPulses(
  cues: readonly Cue[],
  haptics: readonly HapticEvent[] = [],
): HapticPulse[] {
  const pulses: HapticPulse[] = [];

  const hasNearby = (t: number, gap: number): boolean =>
    pulses.some((existing) => Math.abs(existing.time - t) < gap);

  const sortedHaptics = [...haptics].sort((a, b) => a.time - b.time);
  for (const h of sortedHaptics) {
    if (pulses.length >= HAPTIC_MAX_TAPS) break;
    if (h.kind === 'flutter') {
      const steps = Math.max(2, Math.min(5, Math.round(h.duration / 0.075)));
      const stepDt = Math.max(HAPTIC_FAST_SPACING_SEC, h.duration / steps);
      for (let idx = 0; idx < steps && pulses.length < HAPTIC_MAX_TAPS; idx++) {
        const t = h.time + idx * stepDt;
        if (hasNearby(t, HAPTIC_FAST_SPACING_SEC)) continue;
        pulses.push({
          time: t,
          durationMs: Math.max(8, Math.round(10 + 10 * h.intensity)),
          intensity: h.intensity,
        });
      }
      continue;
    }
    if (hasNearby(h.time, HAPTIC_FAST_SPACING_SEC)) continue;
    if (h.kind === 'swell' || h.kind === 'pulse') {
      const durMs = Math.max(
        20,
        Math.min(180, Math.round(h.duration * 260 * (0.45 + 0.55 * h.intensity))),
      );
      pulses.push({ time: h.time, durationMs: durMs, intensity: h.intensity });
      continue;
    }
    const durMs =
      h.kind === 'thud'
        ? Math.max(24, Math.min(140, Math.round(30 + h.duration * 180 * h.intensity)))
        : Math.max(8, Math.round(10 + 18 * h.intensity));
    pulses.push({ time: h.time, durationMs: durMs, intensity: h.intensity });
  }

  for (const cue of cues) {
    if (pulses.length >= HAPTIC_MAX_TAPS) break;
    const durationMs = pulseDurationMs(cue.kind, cue.intensity);
    if (durationMs === null) continue;
    const minGap = cue.intensity > 0.78 ? HAPTIC_FAST_SPACING_SEC : HAPTIC_SPACING_SEC;
    if (hasNearby(cue.time, minGap)) continue;
    pulses.push({ time: cue.time, durationMs, intensity: cue.intensity });
  }

  pulses.sort((a, b) => a.time - b.time);
  return pulses;
}

export function buildHapticPulsesForScript(script: EffectScript): HapticPulse[] {
  return buildHapticPulses(script.cues, script.haptics);
}

/**
 * Builds a Web Vibration API pattern (`[pause, vibrate, pause, vibrate, ...]`, starting with a vibrate
 * or leading `0, pause`) suitable for `navigator.vibrate`, or empty array if no pulses exist.
 */
export function buildVibrationPattern(
  cues: readonly Cue[],
  haptics: readonly HapticEvent[] = [],
): number[] {
  const pulses = buildHapticPulses(cues, haptics);
  if (pulses.length === 0) return [];
  const pattern: number[] = [];
  let cursorMs = 0;
  for (const pulse of pulses) {
    const startMs = Math.max(cursorMs, Math.round(pulse.time * 1000));
    const gapMs = startMs - cursorMs;
    if (pattern.length === 0) {
      if (gapMs > 0) {
        pattern.push(0, gapMs, pulse.durationMs);
      } else {
        pattern.push(pulse.durationMs);
      }
    } else {
      pattern.push(Math.max(10, gapMs), pulse.durationMs);
    }
    cursorMs = startMs + pulse.durationMs;
  }
  return pattern;
}

export interface EffectHapticsHandle {
  play: () => void;
  stop: () => void;
}

/**
 * Best-effort Web haptics via `navigator.vibrate` where supported.
 * Gracefully returns `null` on desktop browsers or Safari/iOS WebKit.
 */
export function createEffectHaptics(script: EffectScript): EffectHapticsHandle | null {
  if (typeof navigator === 'undefined' || typeof navigator.vibrate !== 'function') return null;
  const pattern = buildVibrationPattern(script.cues, script.haptics);
  if (pattern.length === 0) return null;
  let stopped = false;
  return {
    play() {
      if (stopped) return;
      try {
        navigator.vibrate(pattern);
      } catch {
        // Unsupported or blocked by browser policy: fail silently.
      }
    },
    stop() {
      stopped = true;
      try {
        navigator.vibrate(0);
      } catch {
        // Ignore.
      }
    },
  };
}
