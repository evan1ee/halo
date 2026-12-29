import { useEffect, useMemo, useRef, useState } from 'react';
import { Pause, Play } from 'lucide-react';
import { fnv1a64 } from '@/lib/utils';

const SPEEDS = [1, 1.5, 2] as const;

interface AudioPlayerProps {
  src: string;
  durationMs?: number;
  waveform?: number[];
  seed?: string;
}

function formatTime(sec: number): string {
  if (!Number.isFinite(sec) || sec < 0) return '0:00';
  const s = Math.floor(sec);
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}

export function AudioPlayer({ src, durationMs, waveform, seed = src }: AudioPlayerProps) {
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const [playing, setPlaying] = useState(false);
  const [currentTime, setCurrentTime] = useState(0);
  const [duration, setDuration] = useState(durationMs ? durationMs / 1000 : 0);
  const [speedIdx, setSpeedIdx] = useState(0);

  const bars = useMemo(() => {
    if (waveform && waveform.length > 0) {
      const target = 32;
      return Array.from({ length: target }, (_, i) => {
        const idx = Math.min(waveform.length - 1, Math.floor((i * waveform.length) / target));
        return Math.max(0.15, Math.min(1, (waveform[idx] ?? 200) / 1024));
      });
    }
    const base = fnv1a64(seed);
    return Array.from({ length: 32 }, (_, i) => {
      const v = Number((base ^ BigInt(i * 0x9e3779b9)) & 0xffn) / 255;
      return 0.18 + v * 0.72;
    });
  }, [waveform, seed]);

  useEffect(() => {
    const el = audioRef.current;
    if (!el) return;
    el.playbackRate = SPEEDS[speedIdx]!;
  }, [speedIdx]);

  const progress = duration > 0 ? Math.min(1, currentTime / duration) : 0;

  return (
    <div className="flex items-center gap-2.5 min-w-[210px] max-w-[300px]">
      <audio
        ref={audioRef}
        src={src}
        preload="metadata"
        onLoadedMetadata={(e) => {
          const d = e.currentTarget.duration;
          if (Number.isFinite(d) && d > 0) setDuration(d);
        }}
        onTimeUpdate={(e) => setCurrentTime(e.currentTarget.currentTime)}
        onPlay={() => setPlaying(true)}
        onPause={() => setPlaying(false)}
        onEnded={() => {
          setPlaying(false);
          setCurrentTime(0);
        }}
      />
      <button
        type="button"
        aria-label={playing ? 'Pause audio' : 'Play audio'}
        onClick={() => {
          const el = audioRef.current;
          if (!el) return;
          if (playing) el.pause();
          else void el.play();
        }}
        className="h-8 w-8 shrink-0 rounded-full bg-[var(--halo-accent)] text-[var(--halo-on-accent)] flex items-center justify-center cursor-pointer"
      >
        {playing ? <Pause className="h-3.5 w-3.5" /> : <Play className="h-3.5 w-3.5 ml-0.5" />}
      </button>
      <div className="flex-1 min-w-0 space-y-1">
        <div
          className="flex items-center gap-[2px] h-6 cursor-pointer"
          onClick={(e) => {
            const el = audioRef.current;
            if (!el || duration <= 0) return;
            const rect = e.currentTarget.getBoundingClientRect();
            const ratio = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
            el.currentTime = ratio * duration;
            setCurrentTime(el.currentTime);
          }}
        >
          {bars.map((h, i) => {
            const active = i / bars.length <= progress;
            return (
              <div
                key={i}
                className={`flex-1 rounded-full ${active ? 'bg-[var(--halo-accent)]' : 'bg-[var(--halo-text-secondary)]/35'}`}
                style={{ height: `${Math.round(h * 100)}%` }}
              />
            );
          })}
        </div>
        <div className="flex items-center justify-between text-[10px] text-[var(--halo-text-secondary)] tabular-nums">
          <span>{formatTime(playing ? currentTime : duration || currentTime)}</span>
          <button
            type="button"
            onClick={() => setSpeedIdx((i) => (i + 1) % SPEEDS.length)}
            className="font-semibold text-[var(--halo-accent)] hover:underline cursor-pointer"
          >
            {SPEEDS[speedIdx]}×
          </button>
        </div>
      </div>
    </div>
  );
}
