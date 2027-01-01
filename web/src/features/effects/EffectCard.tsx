import { useEffect, useRef } from 'react';
import type { EffectState, EffectTone } from '@/domain/interactive/effect';
import { EffectPlayer } from './EffectPlayer';
import { wireIntensityToPlayer } from './effectScript';
import { warmUpStage } from './haloEmojiStage';

const TONE_GLOW_RGB: Record<EffectTone, string> = {
  orange: '249, 115, 22',
  rose: '244, 63, 94',
  amber: '245, 158, 11',
  violet: '139, 92, 246',
  blue: '59, 130, 246',
  green: '34, 197, 94',
  teal: '20, 184, 166',
};

export interface EffectCardProps {
  effect: EffectState;
  sentMs?: number;
  isPlaying: boolean;
  inlineRequest: EffectState | null;
  soundEnabled: boolean;
  onAppeared: (effect: EffectState, sentMs?: number) => void;
  onToggle: (effect: EffectState) => void;
  onInlineFinished: (effect: EffectState) => void;
}

/**
 * Exact port of iOS `EffectCardView` (`EffectViews.swift`):
 * - Text-free floating effect emoji (`70x70`) over a soft semantic radial glow (no bubble, text, play icon, or border).
 * - Tapping plays (or stops) the effect.
 * - Optional message (`effect.text`) forms out of the effect's elements on screen instead of showing in a chat bubble.
 * - Inline effects (`sparkles` without text) play directly inside the emblem overlay.
 */
export function EffectCard({
  effect,
  sentMs,
  isPlaying,
  inlineRequest,
  soundEnabled,
  onAppeared,
  onToggle,
  onInlineFinished,
}: EffectCardProps) {
  const appearedRef = useRef<string | null>(null);

  useEffect(() => {
    if (appearedRef.current === effect.eventId) return;
    appearedRef.current = effect.eventId;
    warmUpStage();
    onAppeared(effect, sentMs);
  }, [effect, sentMs, onAppeared]);

  const glowRgb = TONE_GLOW_RGB[effect.effect.tone];
  const accessibleLabel = effect.text
    ? `${effect.effect.label}, ${effect.text}`
    : effect.effect.label;

  return (
    <div className="inline-flex items-center gap-2" data-testid="effect-card">
      <button
        type="button"
        onClick={() => onToggle(effect)}
        aria-label={accessibleLabel}
        title={isPlaying ? 'Stop effect' : `Play ${effect.effect.label}`}
        className="relative flex h-[70px] w-[70px] items-center justify-center rounded-full focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--halo-accent)] cursor-pointer select-none"
      >
        <span
          aria-hidden="true"
          className="pointer-events-none absolute inset-0 rounded-full"
          style={{
            background: `radial-gradient(circle, rgba(${glowRgb}, 0.30) 10%, rgba(${glowRgb}, 0) 72%)`,
          }}
        />
        <span
          aria-hidden="true"
          className="relative text-[44px] leading-none transition-transform duration-200 ease-out"
          style={{
            transform: isPlaying ? 'scale(1.12)' : 'scale(1)',
            filter: 'drop-shadow(0 3px 5px rgba(0,0,0,0.22))',
          }}
        >
          {effect.effect.emoji}
        </span>

        {inlineRequest && (
          <EffectPlayer
            key={inlineRequest.eventId}
            effect={inlineRequest.effect.id}
            seed={inlineRequest.seed}
            variation={inlineRequest.variation}
            intensity={wireIntensityToPlayer(inlineRequest.intensity)}
            sound={soundEnabled}
            onFinished={() => onInlineFinished(inlineRequest)}
            className="pointer-events-none absolute -inset-2 overflow-visible"
          />
        )}
      </button>
    </div>
  );
}
