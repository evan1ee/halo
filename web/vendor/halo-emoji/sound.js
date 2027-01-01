// The show's sound: samples rendered by the engine (HaloFXAudio, as on iOS), played with Web Audio. Off until the reader
// turns it on, and no audio context exists before that.
/** The rate `EffectSynth` renders at. */
export const SAMPLE_RATE = 44_100;
export function createSound(makeContext, render) {
    let context, enabled = false;
    let buffer, source;
    /** Counts plays and stops, so that a start the browser held back knows whether it is still wanted. */
    let turn = 0;
    function stop() {
        turn++;
        source?.stop();
        source = undefined;
    }
    return {
        /** Call from a user gesture. */
        enable() {
            enabled = true;
            context ??= makeContext();
            void context.resume();
        },
        disable() {
            enabled = false;
            stop();
        },
        /** The show changed: what was rendered is stale. */
        forget() {
            stop();
            buffer = undefined;
        },
        /** Plays from `offset` seconds into the show. */
        play(offset) {
            stop();
            if (!enabled || !context)
                return;
            if (!buffer) {
                const channels = render();
                if (!channels)
                    return;
                buffer = context.createBuffer(2, channels[0].length, SAMPLE_RATE);
                channels.forEach((samples, i) => buffer.copyToChannel(samples, i));
            }
            const output = context, samples = buffer;
            const start = (at) => {
                if (at >= samples.duration)
                    return;
                source = output.createBufferSource();
                source.buffer = samples;
                source.connect(output.destination);
                source.start(0, at);
            };
            if (output.state !== "suspended")
                return start(offset);
            // Browsers hold sound back until the reader has touched the page: join the picture where it is by then.
            const mine = turn, asked = performance.now();
            void output.resume().then(() => { if (mine === turn)
                start(offset + (performance.now() - asked) / 1000); });
        },
        /** Plays a short one-shot buffer (e.g. a gesture response) when sound is enabled. */
        playBuffer(channels) {
            if (!enabled || !context || !channels || !channels[0]?.length)
                return;
            const oneShot = context.createBuffer(channels.length, channels[0].length, SAMPLE_RATE);
            channels.forEach((samples, i) => oneShot.copyToChannel(samples, i));
            const node = context.createBufferSource();
            node.buffer = oneShot;
            node.connect(context.destination);
            node.start(0);
        },
        stop,
    };
}
