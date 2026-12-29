import { useEffect, useRef } from 'react';
import { buildEffectScript } from './buildScript';
import { createEffectAudio, type EffectAudioHandle } from './effectAudio';
import { createEffectHaptics, type EffectHapticsHandle } from './effectHaptics';
import { drawEffectScript } from './effectRenderer';
import type { EffectPlayerIntensity } from './effectScript';

export interface EffectPlayerProps {
  effect: string;
  seed: bigint;
  variation?: number;
  intensity?: EffectPlayerIntensity;
  message?: string;
  recipe?: string;
  sound?: boolean;
  haptics?: boolean;
  onFinished: () => void;
  className?: string;
}

function prefersReducedMotion(): boolean {
  if (typeof window === 'undefined') return false;
  if (document.documentElement.dataset.reduceMotion === 'true') return true;
  return window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
}

function isLightTheme(): boolean {
  if (typeof document === 'undefined') return false;
  return !document.documentElement.classList.contains('dark');
}

/**
 * Plays one show of the Halo Effects Engine on an HTML5 `<canvas>` (full-screen or inline/preview).
 * Matches iOS `EffectPlayer.swift` & `EffectShow`:
 * - Builds deterministic `EffectScript` from `(effect, seed, size, intensity, message)`
 * - Renders closed-form frame at `elapsed` via `requestAnimationFrame`
 * - Plays synced procedural stereo Web Audio when `sound` is enabled
 * - Respects Reduce Motion: skips particles and displays a calm 2.4s message overlay if `message` is present
 * - Calls `onFinished` once when complete or cancelled
 */
export function EffectPlayer({
  effect,
  seed,
  variation = 1,
  intensity = 'normal',
  message,
  recipe,
  sound = true,
  haptics = true,
  onFinished,
  className,
}: EffectPlayerProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const onFinishedRef = useRef(onFinished);
  useEffect(() => {
    onFinishedRef.current = onFinished;
  }, [onFinished]);

  const reducedMotion = prefersReducedMotion();

  useEffect(() => {
    if (reducedMotion) {
      const trimmed = message?.trim();
      if (!trimmed) {
        return;
      }
      const timer = window.setTimeout(() => {
        onFinishedRef.current();
      }, 2400);
      return () => window.clearTimeout(timer);
    }

    const container = containerRef.current;
    const canvas = canvasRef.current;
    if (!container || !canvas) return;

    const rect = container.getBoundingClientRect();
    const width = Math.max(rect.width, 1);
    const height = Math.max(rect.height, 1);
    const dpr = Math.min(window.devicePixelRatio || 1, 2);

    canvas.width = Math.round(width * dpr);
    canvas.height = Math.round(height * dpr);
    const ctx = canvas.getContext('2d');
    if (!ctx) {
      onFinishedRef.current();
      return;
    }

    const script = buildEffectScript({
      effect,
      seed,
      width,
      height,
      intensity,
      density: 1,
      message,
      recipe,
      variation,
    });

    if (script.duration <= 0) {
      onFinishedRef.current();
      return;
    }

    let audio: EffectAudioHandle | null = null;
    if (sound) {
      audio = createEffectAudio(script);
      audio?.play();
    }
    let buzz: EffectHapticsHandle | null = null;
    if (haptics) {
      buzz = createEffectHaptics(script);
      buzz?.play();
    }

    let rafId = 0;
    let finished = false;
    const startMs = performance.now();

    const finish = () => {
      if (finished) return;
      finished = true;
      onFinishedRef.current();
    };

    const frame = (nowMs: number) => {
      if (finished) return;
      const elapsed = (nowMs - startMs) / 1000;
      if (elapsed >= script.duration) {
        ctx.save();
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        ctx.clearRect(0, 0, width, height);
        ctx.restore();
        finish();
        return;
      }
      ctx.save();
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      drawEffectScript(script, elapsed, ctx, width, height, isLightTheme());
      ctx.restore();
      rafId = window.requestAnimationFrame(frame);
    };

    rafId = window.requestAnimationFrame(frame);

    return () => {
      finished = true;
      if (rafId) window.cancelAnimationFrame(rafId);
      buzz?.stop();
      if (audio) {
        // Let the last echo ring out briefly when finishing naturally, or stop immediately on cancel.
        const handle = audio;
        window.setTimeout(() => handle.stop(), 600);
      }
    };
  }, [effect, seed, variation, intensity, message, recipe, sound, haptics, reducedMotion]);

  if (reducedMotion) {
    const trimmed = message?.trim();
    if (!trimmed) return null;
    return (
      <div
        className={
          className ??
          'pointer-events-none fixed inset-0 z-50 flex items-center justify-center bg-black/55 px-8'
        }
        aria-hidden="true"
      >
        <div className="max-w-lg text-center text-2xl font-bold text-white drop-shadow">
          {trimmed}
        </div>
      </div>
    );
  }

  return (
    <div
      ref={containerRef}
      className={className ?? 'pointer-events-none fixed inset-0 z-50 overflow-hidden'}
      aria-hidden="true"
    >
      <canvas ref={canvasRef} className="h-full w-full block" />
    </div>
  );
}
