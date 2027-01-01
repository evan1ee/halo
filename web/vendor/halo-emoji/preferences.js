// The reader's choices, kept on this device. What they mean for a show is decided by the engine
// (ExperiencePreferenceResolver), not here. Sound is deliberately not kept: it is off on every visit (sound.ts).
/** In the order of the engine's `VisualLevel`. */
export const VISUAL_LEVELS = ["subtle", "balanced", "full"];
const KEY = "halo.preferences";
export function loadPreferences(store) {
    let saved = {};
    try {
        saved = JSON.parse(store.getItem(KEY) ?? "{}") ?? {};
    }
    catch {
        // Unreadable or blocked storage: the defaults.
    }
    return {
        reduceMotion: saved.reduceMotion === true,
        visual: VISUAL_LEVELS.find((level) => level === saved.visual) ?? "full",
    };
}
export function savePreferences(store, preferences) {
    try {
        store.setItem(KEY, JSON.stringify(preferences));
    }
    catch {
        // Blocked or full storage: the choice lasts for this visit.
    }
}
/** The system's setting or the reader's own: either one is enough. */
export const wantsStill = (preferences, systemReducesMotion) => systemReducesMotion || preferences.reduceMotion;
export const visualIndex = (level) => VISUAL_LEVELS.indexOf(level);
