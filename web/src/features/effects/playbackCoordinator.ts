import type { EffectState } from '@/domain/interactive/effect';

/**
 * Exact port of iOS `PlayedEffectsLog` (`EffectPlaybackCoordinator.swift`).
 * Keeps up to 400 played event IDs in `localStorage` so reopening a chat or page
 * never replays an already-seen effect automatically.
 */
export interface PlayedEffectsStorage {
  load(): string[];
  save(ids: string[]): void;
  clear(): void;
}

const STORAGE_KEY = 'halo.interactive.playedEffects';

export class LocalStoragePlayedEffects implements PlayedEffectsStorage {
  load(): string[] {
    if (typeof window === 'undefined') return [];
    try {
      const raw = window.localStorage.getItem(STORAGE_KEY);
      if (!raw) return [];
      const parsed = JSON.parse(raw);
      return Array.isArray(parsed) ? parsed.filter((x): x is string => typeof x === 'string') : [];
    } catch {
      return [];
    }
  }

  save(ids: string[]): void {
    if (typeof window === 'undefined') return;
    try {
      window.localStorage.setItem(STORAGE_KEY, JSON.stringify(ids));
    } catch {
      // Ignore quota / private mode failures.
    }
  }

  clear(): void {
    if (typeof window === 'undefined') return;
    try {
      window.localStorage.removeItem(STORAGE_KEY);
    } catch {
      // Ignore.
    }
  }
}

export class MemoryPlayedEffects implements PlayedEffectsStorage {
  private data: string[] = [];
  load(): string[] {
    return [...this.data];
  }
  save(ids: string[]): void {
    this.data = [...ids];
  }
  clear(): void {
    this.data = [];
  }
}

export class PlayedEffectsLog {
  static readonly limit = 400;

  private readonly storage: PlayedEffectsStorage;
  private order: string[];
  private members: Set<string>;

  constructor(storage: PlayedEffectsStorage = new LocalStoragePlayedEffects()) {
    this.storage = storage;
    this.order = storage.load();
    this.members = new Set(this.order);
  }

  contains(eventId: string): boolean {
    return this.members.has(eventId);
  }

  record(eventId: string): void {
    if (this.members.has(eventId)) return;
    this.members.add(eventId);
    this.order.push(eventId);
    if (this.order.length > PlayedEffectsLog.limit) {
      const dropped = this.order.splice(0, this.order.length - PlayedEffectsLog.limit);
      for (const id of dropped) this.members.delete(id);
    }
    this.storage.save(this.order);
  }

  reset(): void {
    this.order = [];
    this.members.clear();
    this.storage.clear();
  }
}

export interface EffectPlaybackSnapshot {
  playing: EffectState | null;
  playingInline: Record<string, EffectState>;
}

/**
 * Exact port of iOS `EffectPlaybackCoordinator`:
 * - Auto-plays once per device: on live arrival (< 120s old, fullScreen only)
 *   or when the card first appears on screen (< 24h old).
 * - Full-screen effects play one at a time with a queue limit of 3.
 * - Inline effects (`sparkles` without text) play concurrently inside their own cards.
 * - Tapping a card stops it if playing, else replays it.
 * - `cancelAll()` clears everything when switching rooms or hiding the tab.
 */
export class EffectPlaybackCoordinator {
  static readonly queueLimit = 3;
  static readonly liveWindowMs = 120 * 1000;
  static readonly seenWindowMs = 24 * 60 * 60 * 1000;

  private playing: EffectState | null = null;
  private playingInline: Map<string, EffectState> = new Map();
  private queue: EffectState[] = [];
  private listeners: Set<(snap: EffectPlaybackSnapshot) => void> = new Set();

  private readonly log: PlayedEffectsLog;
  private readonly nowMs: () => number;

  constructor(log: PlayedEffectsLog = new PlayedEffectsLog(), nowMs: () => number = () => Date.now()) {
    this.log = log;
    this.nowMs = nowMs;
  }

  subscribe(listener: (snap: EffectPlaybackSnapshot) => void): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  snapshot(): EffectPlaybackSnapshot {
    return {
      playing: this.playing,
      playingInline: Object.fromEntries(this.playingInline),
    };
  }

  private emit(): void {
    const snap = this.snapshot();
    for (const listener of this.listeners) {
      listener(snap);
    }
  }

  isPlaying(eventId: string): boolean {
    return this.playing?.eventId === eventId || this.playingInline.has(eventId);
  }

  /** An effect arrived in the live timeline. Inline ones wait for their card to appear. */
  arrived(request: EffectState, sentMs: number | undefined): void {
    if (request.presentation !== 'fullScreen') return;
    if (this.log.contains(request.eventId)) return;
    if (sentMs == null || this.nowMs() - sentMs >= EffectPlaybackCoordinator.liveWindowMs) return;
    this.autoplay(request);
  }

  /** An effect's card came on screen: auto-plays if unseen on this device and within `seenWindowMs`. */
  cardAppeared(request: EffectState, sentMs: number | undefined): void {
    if (this.log.contains(request.eventId)) return;
    if (sentMs == null || this.nowMs() - sentMs >= EffectPlaybackCoordinator.seenWindowMs) return;
    this.autoplay(request);
  }

  /** The reader tapped an effect's card: stops if playing, else replays. */
  toggle(request: EffectState): void {
    if (this.isPlaying(request.eventId)) {
      this.stop(request.eventId);
      return;
    }
    this.enqueue(request);
  }

  finished(request: EffectState): void {
    if (request.presentation === 'inline') {
      if (this.playingInline.get(request.eventId)?.eventId === request.eventId) {
        this.playingInline.delete(request.eventId);
        this.emit();
      }
      return;
    }
    if (this.playing?.eventId !== request.eventId) return;
    this.playing = this.queue.length > 0 ? this.queue.shift()! : null;
    this.emit();
  }

  stop(eventId: string): void {
    let changed = false;
    if (this.playingInline.delete(eventId)) changed = true;
    const beforeLen = this.queue.length;
    this.queue = this.queue.filter((r) => r.eventId !== eventId);
    if (this.queue.length !== beforeLen) changed = true;
    if (this.playing?.eventId === eventId) {
      this.playing = this.queue.length > 0 ? this.queue.shift()! : null;
      changed = true;
    }
    if (changed) this.emit();
  }

  cancelAll(): void {
    if (!this.playing && this.playingInline.size === 0 && this.queue.length === 0) return;
    this.queue = [];
    this.playing = null;
    this.playingInline.clear();
    this.emit();
  }

  private enqueue(request: EffectState): boolean {
    if (request.presentation === 'inline') {
      if (this.playingInline.has(request.eventId)) return false;
      this.playingInline.set(request.eventId, request);
      this.emit();
      return true;
    }
    if (this.playing?.eventId === request.eventId) return false;
    if (this.queue.some((q) => q.eventId === request.eventId)) return false;
    if (!this.playing) {
      this.playing = request;
      this.emit();
      return true;
    }
    if (this.queue.length < EffectPlaybackCoordinator.queueLimit) {
      this.queue.push(request);
      return true;
    }
    return false;
  }

  private autoplay(request: EffectState): void {
    if (!this.enqueue(request)) return;
    this.log.record(request.eventId);
  }
}

export const deviceEffectCoordinator = new EffectPlaybackCoordinator();
