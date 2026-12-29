import { useEffect, useRef, useState } from 'react';
import { Mic, Send, Square, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/button';

export interface RecordedVoiceNote {
  file: File;
  durationMs: number;
  waveform: number[]; // 64 samples scaled 0..1024 (MSC1767)
}

interface VoiceRecorderBarProps {
  onSend: (note: RecordedVoiceNote) => void;
  onCancel: () => void;
}

function resampleWaveform(samples: number[], bars = 64): number[] {
  if (samples.length === 0) return Array(bars).fill(120);
  const out: number[] = [];
  for (let i = 0; i < bars; i++) {
    const start = Math.floor((i * samples.length) / bars);
    const end = Math.max(start + 1, Math.floor(((i + 1) * samples.length) / bars));
    let sum = 0;
    for (let j = start; j < end; j++) sum += samples[j] ?? 0;
    const avg = sum / (end - start);
    out.push(Math.max(40, Math.min(1024, Math.round(avg * 1024))));
  }
  return out;
}

function pickMimeType(): string {
  if (typeof MediaRecorder === 'undefined') return 'audio/webm';
  for (const candidate of ['audio/ogg;codecs=opus', 'audio/webm;codecs=opus', 'audio/mp4']) {
    if (MediaRecorder.isTypeSupported(candidate)) return candidate;
  }
  return 'audio/webm';
}

export function VoiceRecorderBar({ onSend, onCancel }: VoiceRecorderBarProps) {
  const [elapsedMs, setElapsedMs] = useState(0);
  const [error, setError] = useState<string | null>(null);
  const [bars, setBars] = useState<number[]>(() => Array(24).fill(0.12));

  const recorderRef = useRef<MediaRecorder | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const chunksRef = useRef<Blob[]>([]);
  const samplesRef = useRef<number[]>([]);
  const startRef = useRef<number>(0);
  const cancelledRef = useRef(false);

  useEffect(() => {
    let active = true;
    let timer: ReturnType<typeof setInterval> | null = null;
    let audioCtx: AudioContext | null = null;

    const cleanup = () => {
      if (timer) clearInterval(timer);
      streamRef.current?.getTracks().forEach((t) => t.stop());
      streamRef.current = null;
      if (audioCtx) void audioCtx.close().catch(() => {});
    };

    const start = async () => {
      if (!navigator.mediaDevices?.getUserMedia || typeof MediaRecorder === 'undefined') {
        setError('Voice recording is not supported in this browser.');
        return;
      }
      try {
        const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
        if (!active) {
          stream.getTracks().forEach((t) => t.stop());
          return;
        }
        streamRef.current = stream;
        const mimeType = pickMimeType();
        const recorder = new MediaRecorder(stream, { mimeType });
        recorderRef.current = recorder;
        chunksRef.current = [];
        samplesRef.current = [];
        startRef.current = Date.now();

        let analyser: AnalyserNode | null = null;
        try {
          audioCtx = new AudioContext();
          const source = audioCtx.createMediaStreamSource(stream);
          analyser = audioCtx.createAnalyser();
          analyser.fftSize = 256;
          source.connect(analyser);
        } catch {
          analyser = null;
        }

        recorder.ondataavailable = (ev) => {
          if (ev.data.size > 0) chunksRef.current.push(ev.data);
        };
        recorder.onstop = () => {
          const durationMs = Math.max(500, Date.now() - startRef.current);
          cleanup();
          if (cancelledRef.current) return;
          const ext = mimeType.includes('ogg') ? 'ogg' : mimeType.includes('mp4') ? 'm4a' : 'webm';
          const blob = new Blob(chunksRef.current, { type: mimeType.split(';')[0] });
          const file = new File([blob], `voice-${Date.now()}.${ext}`, { type: blob.type });
          onSend({
            file,
            durationMs,
            waveform: resampleWaveform(samplesRef.current, 64),
          });
        };

        recorder.start(100);
        const buf = analyser ? new Uint8Array(analyser.frequencyBinCount) : null;
        timer = setInterval(() => {
          if (!active) return;
          setElapsedMs(Date.now() - startRef.current);
          let level = 0.2;
          if (analyser && buf) {
            analyser.getByteTimeDomainData(buf);
            let peak = 0;
            for (const b of buf) peak = Math.max(peak, Math.abs(b - 128) / 128);
            level = Math.min(1, Math.max(0.05, peak * 1.8));
          }
          samplesRef.current.push(level);
          setBars((prev) => [...prev.slice(1), level]);
        }, 80);
      } catch (err) {
        setError(err instanceof Error ? err.message : 'Microphone access denied.');
      }
    };

    void start();
    return () => {
      active = false;
      cancelledRef.current = true;
      if (recorderRef.current && recorderRef.current.state !== 'inactive') {
        recorderRef.current.stop();
      } else {
        cleanup();
      }
    };
  }, [onSend]);

  const secs = Math.floor(elapsedMs / 1000);
  const timeLabel = `${Math.floor(secs / 60)}:${String(secs % 60).padStart(2, '0')}`;

  if (error) {
    return (
      <div className="flex items-center justify-between gap-2 rounded-2xl border border-[var(--halo-danger)]/40 bg-[var(--halo-danger)]/10 px-3 py-2 text-xs text-[var(--halo-danger)]">
        <span className="truncate">{error}</span>
        <Button size="small" variant="ghost" onClick={onCancel}>Close</Button>
      </div>
    );
  }

  return (
    <div className="flex items-center gap-2 rounded-2xl border border-[var(--halo-accent)]/40 bg-[var(--halo-bg-primary)] px-3 py-2">
      <Button
        variant="ghost"
        size="iconSm"
        aria-label="Cancel voice recording"
        onClick={() => {
          cancelledRef.current = true;
          if (recorderRef.current && recorderRef.current.state !== 'inactive') recorderRef.current.stop();
          onCancel();
        }}
      >
        <Trash2 className="h-4 w-4 text-[var(--halo-danger)]" />
      </Button>
      <Mic className="h-4 w-4 text-[var(--halo-danger)] animate-pulse shrink-0" />
      <span className="font-mono text-xs font-semibold tabular-nums w-10">{timeLabel}</span>
      <div className="flex-1 flex items-center gap-[2px] h-6 overflow-hidden">
        {bars.map((b, idx) => (
          <div
            key={idx}
            className="flex-1 rounded-full bg-[var(--halo-accent)]"
            style={{ height: `${Math.max(15, Math.round(b * 100))}%` }}
          />
        ))}
      </div>
      <Button
        variant="accent"
        size="iconSm"
        aria-label="Send voice note"
        onClick={() => {
          cancelledRef.current = false;
          if (recorderRef.current && recorderRef.current.state !== 'inactive') {
            recorderRef.current.stop();
          } else {
            onCancel();
          }
        }}
      >
        {elapsedMs < 500 ? <Square className="h-3.5 w-3.5" /> : <Send className="h-3.5 w-3.5" />}
      </Button>
    </div>
  );
}
