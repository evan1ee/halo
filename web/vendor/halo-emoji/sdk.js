import { loadEngine } from "./engine.js";
import { createGestureTracker } from "./interactions.js";
import { visualIndex, wantsStill } from "./preferences.js";
import { createRenderer } from "./renderer.js";
import { createSound } from "./sound.js";
import { rasterizeMessage, textBitmapSize } from "./text.js";
export async function createHaloEmojiPlayer(options) {
    let stageWidth = options.stageWidth ?? 390;
    let stageHeight = options.stageHeight ?? 844;
    let scale = Math.min(options.scale ?? (typeof devicePixelRatio === "number" ? devicePixelRatio : 2), 3);
    const baseURL = options.baseURL ?? new URL("../dist/", import.meta.url);
    const shadersURL = options.shadersURL ?? new URL("../shaders/", import.meta.url);
    const engine = options.engine ?? await loadEngine(baseURL);
    let pixelWidth = Math.round(stageWidth * scale);
    let pixelHeight = Math.round(stageHeight * scale);
    options.canvas.width = pixelWidth;
    options.canvas.height = pixelHeight;
    const renderer = options.renderer ?? await createRenderer(options.canvas, engine, shadersURL, options.rendererOptions);
    const sound = options.sound ?? createSound(() => new AudioContext(), () => engine.sound());
    const mediaQuery = !options.systemReducedMotion && typeof matchMedia === "function"
        ? matchMedia("(prefers-reduced-motion: reduce)")
        : undefined;
    const systemReduced = options.systemReducedMotion ?? (() => mediaQuery?.matches ?? false);
    const requestFrame = options.requestFrame ?? ((cb) => requestAnimationFrame(cb));
    const cancelFrame = options.cancelFrame ?? ((id) => cancelAnimationFrame(id));
    const now = options.now ?? (() => performance.now());
    const rasterize = options.rasterizeText ?? rasterizeMessage;
    let preferences = { reduceMotion: false, visual: "full", ...options.preferences };
    let recipeId;
    let loadedSource;
    let seed = 42;
    let intensity = "normal";
    let lightMode = options.lightMode ?? false;
    let variation = 2;
    let duration = 0;
    let still = false;
    let time = 0;
    let playing = false;
    let rafId = 0;
    let soundEnabled = false;
    let disposed = false;
    let contextLost = renderer.isLost();
    let messageText;
    const unsubscribeLoss = renderer.onContextLost((reason) => {
        contextLost = true;
        stop(false);
        options.onContextLost?.(reason);
        emit();
    });
    function getState() {
        return {
            recipeId,
            time,
            duration,
            playing,
            still,
            soundEnabled,
            backend: renderer.backend,
            contextLost,
            disposed,
        };
    }
    function emit() {
        options.onStateChange?.(getState());
    }
    function assertAlive() {
        if (disposed)
            throw new Error("HaloEmojiPlayer has been disposed");
    }
    function applyMessage(text) {
        const trimmed = text?.trim();
        messageText = trimmed || undefined;
        if (messageText) {
            const bmp = textBitmapSize(stageHeight);
            engine.setMessage(messageText, bmp.width, bmp.height, rasterize(messageText, bmp.width, bmp.height));
        }
        else {
            engine.clearMessage();
        }
    }
    function draw(at) {
        if (disposed || contextLost || !loadedSource)
            return;
        time = Math.max(0, Math.min(at, duration));
        renderer.draw(engine.frame(time, pixelWidth, pixelHeight, scale, lightMode), pixelWidth, pixelHeight);
        if (options.canvas.style) {
            options.canvas.style.opacity = String(engine.opacity(time));
        }
        emit();
    }
    function stop(ringOut = false) {
        if (!ringOut) {
            sound.stop();
            engine.clearResponses();
        }
        if (rafId) {
            cancelFrame(rafId);
            rafId = 0;
        }
        if (playing) {
            playing = false;
            emit();
        }
    }
    function prepareCurrent() {
        if (!loadedSource)
            return;
        still = wantsStill(preferences, systemReduced());
        const result = loadedSource.kind === "catalogue"
            ? engine.prepare(loadedSource.id, seed, stageWidth, stageHeight, still, visualIndex(preferences.visual), variation, intensity)
            : engine.prepareLoaded(seed, stageWidth, stageHeight, still, visualIndex(preferences.visual), variation, intensity);
        if (result.missing) {
            throw new Error(`${recipeId ?? "recipe"} needs capabilities the web player cannot draw yet (${result.missing})`);
        }
        duration = result.duration;
        time = 0;
    }
    function loadCatalogue(id, loadOptions) {
        assertAlive();
        stop(false);
        sound.forget();
        seed = loadOptions?.seed ?? seed;
        variation = loadOptions?.variation ?? variation;
        intensity = loadOptions?.intensity ?? intensity;
        if (loadOptions && "message" in loadOptions)
            applyMessage(loadOptions.message);
        recipeId = id;
        loadedSource = { kind: "catalogue", id };
        prepareCurrent();
        draw(0);
        return { id, duration, still };
    }
    function loadRecipe(json, loadOptions) {
        assertAlive();
        stop(false);
        sound.forget();
        seed = loadOptions?.seed ?? seed;
        variation = loadOptions?.variation ?? variation;
        intensity = loadOptions?.intensity ?? intensity;
        if (loadOptions && "message" in loadOptions)
            applyMessage(loadOptions.message);
        const bytes = typeof json === "string" ? new TextEncoder().encode(json) : json;
        const loaded = engine.load(bytes);
        if (!loaded.ok) {
            if (loaded.fallback) {
                const fb = loadCatalogue(loaded.fallback, { seed, variation, intensity });
                return { ...fb, fellBackFrom: "inline" };
            }
            throw new Error("Recipe was rejected by the engine and declared no playable fallback");
        }
        recipeId = "inline";
        loadedSource = { kind: "inline", bytes };
        prepareCurrent();
        draw(0);
        return { id: recipeId, duration, still };
    }
    function play() {
        assertAlive();
        if (contextLost || !loadedSource || playing)
            return;
        const startAt = time < duration ? time : 0;
        const began = now() - startAt * 1000;
        playing = true;
        sound.play(startAt);
        emit();
        const tick = () => {
            if (!playing || disposed || contextLost)
                return;
            const at = Math.min((now() - began) / 1000, duration);
            draw(at);
            if (at < duration) {
                rafId = requestFrame(tick);
            }
            else {
                stop(true);
            }
        };
        rafId = requestFrame(tick);
    }
    function pause() {
        stop(false);
    }
    function seek(at) {
        assertAlive();
        stop(false);
        draw(at);
    }
    function setPreferences(partial) {
        assertAlive();
        preferences = { ...preferences, ...partial };
        const wasAt = time;
        stop(false);
        sound.forget();
        if (loadedSource) {
            prepareCurrent();
            draw(Math.min(wasAt, duration));
        }
        else {
            emit();
        }
    }
    function setSoundEnabled(enabled) {
        assertAlive();
        soundEnabled = enabled;
        if (enabled)
            sound.enable();
        else
            sound.disable();
        emit();
    }
    function setMessage(message) {
        assertAlive();
        applyMessage(message);
        if (loadedSource) {
            const wasAt = time;
            stop(false);
            sound.forget();
            prepareCurrent();
            draw(Math.min(wasAt, duration));
        }
    }
    function setLightMode(light) {
        assertAlive();
        if (light === lightMode)
            return;
        lightMode = light;
        if (!playing)
            draw(time);
    }
    function setStage(width, height, nextScale = scale) {
        assertAlive();
        const capped = Math.min(nextScale, 3);
        if (width === stageWidth && height === stageHeight && capped === scale)
            return;
        [stageWidth, stageHeight, scale] = [width, height, capped];
        pixelWidth = options.canvas.width = Math.round(width * scale);
        pixelHeight = options.canvas.height = Math.round(height * scale);
        if (!loadedSource)
            return;
        const wasAt = time;
        if (messageText)
            applyMessage(messageText);
        prepareCurrent();
        draw(Math.min(wasAt, duration));
    }
    function triggerGesture(kind, x, y, strength = 1) {
        if (disposed || contextLost || !playing || still)
            return 0;
        const responseId = engine.interact(kind, x, y, strength, time);
        if (responseId)
            sound.playBuffer(engine.responseSound(responseId));
        return responseId;
    }
    function attachPointerGestures() {
        const tracker = createGestureTracker(({ kind, x, y, strength }) => {
            triggerGesture(kind, x, y, strength);
        });
        const toStage = (event) => {
            const rect = options.canvas.getBoundingClientRect();
            return {
                x: ((event.clientX - rect.left) / Math.max(rect.width, 1)) * stageWidth,
                y: ((event.clientY - rect.top) / Math.max(rect.height, 1)) * stageHeight,
            };
        };
        const onDown = (event) => {
            const pt = toStage(event);
            tracker.down(pt.x, pt.y, event.timeStamp);
        };
        const onMove = (event) => {
            const pt = toStage(event);
            tracker.move(pt.x, pt.y, event.timeStamp);
        };
        const onUp = (event) => {
            const pt = toStage(event);
            tracker.up(pt.x, pt.y, event.timeStamp);
        };
        const onCancel = () => tracker.cancel();
        options.canvas.addEventListener("pointerdown", onDown);
        options.canvas.addEventListener("pointermove", onMove);
        options.canvas.addEventListener("pointerup", onUp);
        options.canvas.addEventListener("pointercancel", onCancel);
        return () => {
            options.canvas.removeEventListener("pointerdown", onDown);
            options.canvas.removeEventListener("pointermove", onMove);
            options.canvas.removeEventListener("pointerup", onUp);
            options.canvas.removeEventListener("pointercancel", onCancel);
        };
    }
    const handleSystemMotionChange = () => {
        if (disposed || !loadedSource)
            return;
        const wasAt = time;
        stop(false);
        sound.forget();
        prepareCurrent();
        draw(Math.min(wasAt, duration));
    };
    mediaQuery?.addEventListener("change", handleSystemMotionChange);
    function dispose() {
        if (disposed)
            return;
        stop(false);
        disposed = true;
        sound.disable();
        sound.forget();
        mediaQuery?.removeEventListener("change", handleSystemMotionChange);
        unsubscribeLoss();
        renderer.dispose();
        emit();
    }
    return {
        backend: renderer.backend,
        recipes: engine.recipes,
        loadCatalogue,
        loadRecipe,
        play,
        pause,
        stop,
        seek,
        setPreferences,
        setSoundEnabled,
        setMessage,
        setLightMode,
        setStage,
        triggerGesture,
        attachPointerGestures,
        getState,
        dispose,
    };
}
