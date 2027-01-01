import { useEffect, useRef, useState } from 'react';
import { EFFECT_CURRENT_VARIATION } from '@/domain/interactive/effect';
import { createRecipeHaptics } from './recipeHaptics';
import { prefersReducedMotion, returnStage, takeStage, type HaloEmojiStage } from './haloEmojiStage';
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

/** Most pixels per point, as on iOS (`EffectBackend.maximumScale`). */
const MAX_SCALE = 2;
/** How long the plain message stays when the show itself can't play. */
const MESSAGE_MS = 2400;
/** Layout that moves the stage less than this leaves the show alone (iOS `StageSize`). */
const RESIZE_JITTER = 4;
/** A show's last echo after its picture has ended. */
const RING_OUT_MS = 1500;

function isLightTheme(): boolean {
  return !document.documentElement.classList.contains('dark');
}

/**
 * Plays one show with the engine iOS plays it with (`HaloFX`, through `haloEmojiStage`), so the same message is the same
 * show on both: recipe, seed, variation, intensity, formed message, theme, and the still shown under Reduce Motion.
 * Where the engine can't run (no WebGPU or WebGL 2, or offline) no other picture stands in for it: an attached message is
 * shown as plain text. Calls `onFinished` once.
 */
export function EffectPlayer({
  effect,
  seed,
  variation = EFFECT_CURRENT_VARIATION,
  intensity = 'normal',
  message,
  recipe,
  sound = true,
  haptics = true,
  onFinished,
  className,
}: EffectPlayerProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const onFinishedRef = useRef(onFinished);
  useEffect(() => {
    onFinishedRef.current = onFinished;
  }, [onFinished]);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    const container = containerRef.current;
    if (!container) return;
    let ended = false;
    let completed = false;
    let stage: HaloEmojiStage | null = null;
    let resize: ResizeObserver | null = null;
    let timer = 0;
    let stopHaptics: (() => void) | null = null;

    const release = () => {
      resize?.disconnect();
      resize = null;
      stopHaptics?.();
      stopHaptics = null;
      if (stage) returnStage(stage, completed && sound ? RING_OUT_MS : 0);
      stage = null;
    };
    const finish = () => {
      if (ended) return;
      ended = true;
      onFinishedRef.current();
    };
    const fail = (error: unknown) => {
      if (ended) return;
      console.warn('Halo Emoji could not play', error);
      release();
      setFailed(true);
      timer = window.setTimeout(finish, MESSAGE_MS);
    };

    const start = async () => {
      const taken = await takeStage();
      if (ended) return returnStage(taken);
      stage = taken;
      const { player, canvas } = taken;
      const measured = () => {
        const { width, height } = container.getBoundingClientRect();
        return { width: Math.max(Math.round(width), 1), height: Math.max(Math.round(height), 1) };
      };
      let size = measured();
      const fit = () => player.setStage(size.width, size.height, Math.min(window.devicePixelRatio || 1, MAX_SCALE));
      player.stop();
      player.setLightMode(isLightTheme());
      const options = { seed, variation, intensity, message };
      fit();
      if (recipe) player.loadRecipe(recipe, options);
      else player.loadCatalogue(effect, options);

      taken.onLost = () => fail(new Error('the GPU context was lost'));
      taken.onState = (state) => {
        player.setLightMode(isLightTheme());
        if (!state.playing && state.time >= state.duration) {
          completed = true;
          finish();
        }
      };
      container.append(canvas);
      resize = new ResizeObserver(() => {
        const next = measured();
        if (Math.abs(next.width - size.width) < RESIZE_JITTER && Math.abs(next.height - size.height) < RESIZE_JITTER) return;
        size = next;
        fit();
      });
      resize.observe(container);
      player.setSoundEnabled(sound);
      player.play();
      if (haptics && !prefersReducedMotion()) {
        void createRecipeHaptics(effect, recipe, { seed, variation, intensity }).then((buzz) => {
          if (ended || !buzz) return;
          buzz.play();
          stopHaptics = buzz.stop;
        });
      }
    };
    start().catch(fail);

    return () => {
      ended = true;
      window.clearTimeout(timer);
      release();
    };
  }, [effect, seed, variation, intensity, message, recipe, sound, haptics]);

  const text = message?.trim();
  return (
    <div
      ref={containerRef}
      className={className ?? 'pointer-events-none fixed inset-0 z-50 overflow-hidden'}
      aria-hidden="true"
    >
      {failed && text && (
        <div className="flex h-full w-full items-center justify-center bg-black/55 px-8">
          <div className="max-w-lg text-center text-2xl font-bold text-white drop-shadow">{text}</div>
        </div>
      )}
    </div>
  );
}
