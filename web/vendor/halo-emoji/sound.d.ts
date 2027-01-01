/** The rate `EffectSynth` renders at. */
export declare const SAMPLE_RATE = 44100;
export declare function createSound(makeContext: () => AudioContext, render: () => Float32Array[] | undefined): {
    /** Call from a user gesture. */
    enable(): void;
    disable(): void;
    /** The show changed: what was rendered is stale. */
    forget(): void;
    /** Plays from `offset` seconds into the show. */
    play(offset: number): void;
    /** Plays a short one-shot buffer (e.g. a gesture response) when sound is enabled. */
    playBuffer(channels: Float32Array[] | undefined): void;
    stop: () => void;
};
