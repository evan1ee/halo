import type { Engine, Intensity } from "./engine.ts";
import { type Preferences } from "./preferences.ts";
import { type Renderer, type RendererBackend, type RendererOptions } from "./renderer.ts";
export interface SoundController {
    enable(): void;
    disable(): void;
    forget(): void;
    play(offset: number): void;
    playBuffer(channels: Float32Array[] | undefined): void;
    stop(): void;
}
export interface HaloEmojiLoadOptions {
    /** Up to 64 bits: a seed derived from an event id needs a bigint. */
    seed?: number | bigint;
    variation?: number;
    intensity?: Intensity;
    message?: string;
}
export interface HaloEmojiPlayerState {
    recipeId: string | undefined;
    time: number;
    duration: number;
    playing: boolean;
    still: boolean;
    soundEnabled: boolean;
    backend: RendererBackend;
    contextLost: boolean;
    disposed: boolean;
}
export interface HaloEmojiPlayerOptions {
    canvas: HTMLCanvasElement;
    baseURL?: URL;
    shadersURL?: URL;
    stageWidth?: number;
    stageHeight?: number;
    scale?: number;
    /** The page behind the canvas is light. */
    lightMode?: boolean;
    rendererOptions?: RendererOptions;
    preferences?: Partial<Preferences>;
    onStateChange?: (state: HaloEmojiPlayerState) => void;
    onContextLost?: (reason: string) => void;
    /** Optional dependency overrides (primarily for Node tests and custom hosts). */
    engine?: Engine;
    renderer?: Renderer;
    sound?: SoundController;
    systemReducedMotion?: () => boolean;
    requestFrame?: (cb: () => void) => number;
    cancelFrame?: (id: number) => void;
    now?: () => number;
    rasterizeText?: (message: string, width: number, height: number) => Uint8Array;
}
export interface HaloEmojiPlayer {
    readonly backend: RendererBackend;
    readonly recipes: string[];
    loadCatalogue(id: string, options?: HaloEmojiLoadOptions): {
        id: string;
        duration: number;
        still: boolean;
    };
    loadRecipe(json: string | Uint8Array, options?: HaloEmojiLoadOptions): {
        id: string;
        duration: number;
        still: boolean;
        fellBackFrom?: string;
    };
    play(): void;
    pause(): void;
    stop(ringOut?: boolean): void;
    seek(time: number): void;
    setPreferences(partial: Partial<Preferences>): void;
    setSoundEnabled(enabled: boolean): void;
    setMessage(message: string | undefined): void;
    setLightMode(light: boolean): void;
    /** A new stage size in points; the show is laid out again at the same moment. */
    setStage(width: number, height: number, scale?: number): void;
    triggerGesture(kind: "tap" | "longPress" | "drag", x: number, y: number, strength?: number): number;
    attachPointerGestures(): () => void;
    getState(): HaloEmojiPlayerState;
    dispose(): void;
}
export declare function createHaloEmojiPlayer(options: HaloEmojiPlayerOptions): Promise<HaloEmojiPlayer>;
