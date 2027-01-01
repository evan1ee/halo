/** The sections of a frame, in the order `Web.frame` writes them. */
export declare const SECTIONS: readonly ["points", "lights", "behind", "below", "back", "light", "shadows", "characters", "front", "glyphs", "rings", "vignettes", "post", "bloom", "camera", "backPlaces", "lightPlaces", "shadowPlaces", "frontPlaces", "liquidsBehind", "liquidsInFront", "places"];
export type Frame = Record<(typeof SECTIONS)[number], Uint32Array<ArrayBuffer>>;
/** How big the message asks the show to be, in the order of the engine's `EffectIntensity`. */
export declare const INTENSITIES: readonly ["subtle", "normal", "epic"];
export type Intensity = (typeof INTENSITIES)[number];
/** `load` replaces `fetch` for a host that keeps the engine's files its own way (compressed, say). */
export declare function loadEngine(base: URL, load?: (url: URL) => Promise<Response>): Promise<{
    /** False when the WebAssembly build predates this player and ignores part of what it is asked. */
    current: boolean;
    /** The catalogue's recipe ids. */
    recipes: string[];
    /** Compiles a catalogue recipe. `missing` is 0 when everything it needs can be drawn. */
    prepare(id: string, seed: number | bigint, width: number, height: number, reduceMotion: boolean, visual: number, variation?: number, intensity?: Intensity): {
        missing: number;
        duration: number;
    };
    /** Reads a recipe's JSON. When it is refused, `fallback` is the recipe it asks for instead, if any. */
    load(json: Uint8Array): {
        ok: true;
        fallback?: undefined;
    } | {
        ok: false;
        fallback: string | undefined;
    };
    /** `prepare` for the recipe last loaded. */
    prepareLoaded(seed: number | bigint, width: number, height: number, reduceMotion: boolean, visual: number, variation?: number, intensity?: Intensity): {
        missing: number;
        duration: number;
    };
    /** One frame, over a light or dark page; the views are good until the next call. */
    frame(time: number, width: number, height: number, scale: number, light?: boolean): Frame;
    opacity(time: number): number;
    /** The prepared show's sound as left and right samples at 44.1 kHz, or nothing if the rules allow none. */
    sound(volume?: number): Float32Array<ArrayBuffer>[] | undefined;
    /** Triggers a gesture response; returns its 1-based index, or 0 if ignored. */
    interact(gesture: "tap" | "longPress" | "drag", x: number, y: number, strength: number, time: number): number;
    /** Renders the sound cue for a 1-based gesture response index, or undefined if silent. */
    responseSound(index: number, volume?: number): Float32Array<ArrayBuffer>[] | undefined;
    clearResponses(): void;
    /** Supplies an optional message and its 8-bit alpha mask for `text.formation`. */
    setMessage(text: string, width: number, height: number, alphaMask: Uint8Array): void;
    clearMessage(): void;
    emoji(index: number): string;
    texture(which: number, length: number): Uint8Array<ArrayBuffer>;
}>;
export type Engine = Awaited<ReturnType<typeof loadEngine>>;
