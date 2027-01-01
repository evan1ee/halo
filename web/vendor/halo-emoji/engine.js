// The Swift engine in WebAssembly (packages/web/player/wasm/Exports.swift).
import { wasi } from "./wasi.js";
/** The sections of a frame, in the order `Web.frame` writes them. */
export const SECTIONS = ["points", "lights", "behind", "below", "back", "light", "shadows", "characters", "front", "glyphs",
    "rings", "vignettes", "post", "bloom", "camera",
    "backPlaces", "lightPlaces", "shadowPlaces", "frontPlaces", "liquidsBehind", "liquidsInFront", "places"];
/** How big the message asks the show to be, in the order of the engine's `EffectIntensity`. */
export const INTENSITIES = ["subtle", "normal", "epic"];
/** `load` replaces `fetch` for a host that keeps the engine's files its own way (compressed, say). */
export async function loadEngine(base, load = (url) => fetch(url)) {
    const get = async (path) => {
        const response = await load(new URL(path, base));
        if (!response.ok)
            throw new Error(`${path}: ${response.status}`);
        return response;
    };
    const names = await (await get("res/files.json")).json();
    const files = new Map(await Promise.all(names.map(async (name) => [name, new Uint8Array(await (await get(`res/${name}`)).arrayBuffer())])));
    let exports;
    const { instance } = await WebAssembly.instantiateStreaming(get("halo.wasm"), {
        wasi_snapshot_preview1: wasi(files, () => exports.memory),
    });
    exports = instance.exports;
    exports._initialize();
    // WebAssembly drops arguments it does not know, so an older build would quietly play the wrong theme and intensity.
    const current = exports.hf_prepare.length === 9 && exports.hf_frame.length === 5;
    if (!current)
        console.warn("halo.wasm is older than this player: it ignores the theme, the intensity and long seeds. Rebuild it.");
    const bytes = (at, length) => new Uint8Array(exports.memory.buffer, at, length);
    function compile(index, seed, width, height, reduceMotion, visual, variation = 0, intensity = "normal") {
        const whole = BigInt.asUintN(64, BigInt(seed));
        const missing = exports.hf_prepare(index, Number(whole & 0xffffffffn), width, height, Number(reduceMotion), visual, variation, INTENSITIES.indexOf(intensity), Number(whole >> 32n));
        return { missing, duration: exports.hf_duration() };
    }
    return {
        /** False when the WebAssembly build predates this player and ignores part of what it is asked. */
        current,
        /** The catalogue's recipe ids. */
        recipes: names.filter((name) => name.startsWith("CatalogueV5/")).map((name) => name.slice(12).split(".")[0]).sort(),
        /** Compiles a catalogue recipe. `missing` is 0 when everything it needs can be drawn. */
        prepare(id, seed, width, height, reduceMotion, visual, variation = 0, intensity) {
            const name = new TextEncoder().encode(id);
            bytes(exports.hf_name(), name.length).set(name);
            const index = exports.hf_find(name.length);
            if (index < 0)
                throw new Error(`unknown recipe ${id}`);
            return compile(index, seed, width, height, reduceMotion, visual, variation, intensity);
        },
        /** Reads a recipe's JSON. When it is refused, `fallback` is the recipe it asks for instead, if any. */
        load(json) {
            const at = exports.hf_input(json.length);
            bytes(at, json.length).set(json);
            if (exports.hf_load())
                return { ok: true };
            const fallback = new TextDecoder().decode(bytes(exports.hf_fallback(), exports.hf_fallback_length()).slice());
            return { ok: false, fallback: fallback || undefined };
        },
        /** `prepare` for the recipe last loaded. */
        prepareLoaded(seed, width, height, reduceMotion, visual, variation = 0, intensity) {
            return compile(-1, seed, width, height, reduceMotion, visual, variation, intensity);
        },
        /** One frame, over a light or dark page; the views are good until the next call. */
        frame(time, width, height, scale, light = false) {
            exports.hf_frame(time, width, height, scale, Number(light));
            const at = exports.hf_buffer(), memory = exports.memory.buffer;
            const table = new Uint32Array(memory, at, SECTIONS.length * 2);
            return Object.fromEntries(SECTIONS.map((name, i) => [name, new Uint32Array(memory, at + table[i * 2] * 4, table[i * 2 + 1])]));
        },
        opacity(time) {
            return exports.hf_opacity(time);
        },
        /** The prepared show's sound as left and right samples at 44.1 kHz, or nothing if the rules allow none. */
        sound(volume = 1) {
            const frames = exports.hf_sound(volume);
            if (!frames)
                return undefined;
            const memory = exports.memory.buffer;
            return [0, 1].map((channel) => new Float32Array(memory, exports.hf_sound_channel(channel), frames).slice());
        },
        /** Triggers a gesture response; returns its 1-based index, or 0 if ignored. */
        interact(gesture, x, y, strength, time) {
            const code = gesture === "tap" ? 0 : gesture === "longPress" ? 1 : 2;
            return exports.hf_interact(code, x, y, strength, time);
        },
        /** Renders the sound cue for a 1-based gesture response index, or undefined if silent. */
        responseSound(index, volume = 1) {
            const frames = exports.hf_response_sound(index, volume);
            if (!frames)
                return undefined;
            const memory = exports.memory.buffer;
            return [0, 1].map((channel) => new Float32Array(memory, exports.hf_sound_channel(channel), frames).slice());
        },
        clearResponses() {
            exports.hf_clear_responses();
        },
        /** Supplies an optional message and its 8-bit alpha mask for `text.formation`. */
        setMessage(text, width, height, alphaMask) {
            const encoded = new TextEncoder().encode(text);
            const msgPtr = exports.hf_message_buffer(encoded.length);
            bytes(msgPtr, encoded.length).set(encoded);
            const bmpPtr = exports.hf_text_bitmap(width, height);
            bytes(bmpPtr, alphaMask.length).set(alphaMask);
        },
        clearMessage() {
            exports.hf_clear_message();
        },
        emoji(index) {
            return new TextDecoder().decode(bytes(exports.hf_emoji(index), exports.hf_emoji_length(index)).slice());
        },
        texture(which, length) {
            return bytes(exports.hf_texture(which), length).slice();
        },
    };
}
