import type { Cue, CueKind, EffectScript } from './effectScript';

export const HAPTIC_SPACING_SEC = 0.11;
export const HAPTIC_MAX_TAPS = 16;

interface HapticPulse {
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
      return null;
  }
}

/**
 * Converts a sorted script cue list into spaced tactile pulses matching iOS `EffectHapticsEngine`.
 * Ambient cues produce no pulses so peaceful effects stay completely still.
 */
export function buildHapticPulses(cues: readonly Cue[]): HapticPulse[] {
  const pulses: HapticPulse[] = [];
  let last = -Infinity;
  for (const cue of cues) {
    if (pulses.length >= HAPTIC_MAX_TAPS) break;
    const durationMs = pulseDurationMs(cue.kind, cue.intensity);
    if (durationMs === null) continue;
    const minGap = cue.intensity > 0.8 ? 0.06 : HAPTIC_SPACING_SEC;
    if (cue.time - last < minGap) continue;
    last = cue.time;
    pulses.push({ time: cue.time, durationMs, intensity: cue.intensity });
  }
  return pulses;
}

/**
 * Builds a Web Vibration API pattern (`[pause, vibrate, pause, vibrate, ...]`, starting with a vibrate
 * or leading `0, pause`) suitable for `navigator.vibrate`, or empty array if the effect is still.
 */
export function buildVibrationPattern(cues: readonly Cue[]): number[] {
  const pulses = buildHapticPulses(cues);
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
 * Gracefully returns `null` on desktop browsers, Safari/iOS WebKit, or still/ambient effects.
 */
export function createEffectHaptics(script: EffectScript): EffectHapticsHandle | null {
  if (typeof navigator === 'undefined' || typeof navigator.vibrate !== 'function') return null;
  const pattern = buildVibrationPattern(script.cues);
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
