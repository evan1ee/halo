/** In the order of the engine's `VisualLevel`. */
export declare const VISUAL_LEVELS: readonly ["subtle", "balanced", "full"];
export type Preferences = {
    reduceMotion: boolean;
    visual: (typeof VISUAL_LEVELS)[number];
};
type Store = Pick<Storage, "getItem" | "setItem">;
export declare function loadPreferences(store: Store): Preferences;
export declare function savePreferences(store: Store, preferences: Preferences): void;
/** The system's setting or the reader's own: either one is enough. */
export declare const wantsStill: (preferences: Preferences, systemReducesMotion: boolean) => boolean;
export declare const visualIndex: (level: Preferences["visual"]) => number;
export {};
