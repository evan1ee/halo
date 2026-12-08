import type { AcousticSpace, Cue, EffectScript } from './effectScript';
import { SplitMix } from './splitMix';

const SAMPLE_RATE = 44_100;

function echo(
  samples: Float32Array,
  delays: readonly number[],
  gains: readonly number[],
  damping = 0.25,
): void {
  const dry = new Float32Array(samples);
  for (let d = 0; d < delays.length; d++) {
    const offset = Math.trunc(delays[d]! * SAMPLE_RATE);
    const gain = gains[d]!;
    let smooth = 0;
    for (let index = offset; index < samples.length; index++) {
      smooth += damping * (dry[index - offset]! - smooth);
      samples[index] = samples[index]! + smooth * gain;
    }
  }
}

function synthesizeVoice(cue: Cue, noise: SplitMix): Float32Array {
  const level = cue.intensity;
  const pitch = Math.max(0.25, Math.min(4.0, cue.pitch ?? 1));
  const white = (): number => noise.unit() * 2 - 1;
  let low = 0;
  let high = 0;
  let previous = 0;
  const lowPass = (input: number, amount: number): number => {
    const clamped = Math.min(Math.max(amount, 0.004), 0.95);
    low += clamped * (input - low);
    return low;
  };
  const highPass = (input: number): number => {
    high = 0.92 * (high + input - previous);
    previous = input;
    return high;
  };
  const samples = (seconds: number, body: (time: number, idx: number) => number): Float32Array => {
    const len = Math.trunc(seconds * SAMPLE_RATE);
    const out = new Float32Array(len);
    for (let i = 0; i < len; i++) {
      out[i] = body(i / SAMPLE_RATE, i);
    }
    return out;
  };

  switch (cue.kind) {
    case 'boom': {
      let phase = 0;
      const lpScale = Math.min(1.8, Math.max(0.5, pitch));
      return samples(1.8, (time) => {
        phase += (2 * Math.PI * ((38 + 34 * Math.exp(-time * 5)) * pitch)) / SAMPLE_RATE;
        const thump = Math.sin(phase) * Math.exp(-time * 5.5) * 0.9;
        const rumble =
          lowPass(white(), (0.02 + 0.2 * Math.exp(-time * 6)) * lpScale) *
          Math.exp(-time * 2.6) *
          3.2;
        const crack = time < 0.03 ? white() * (1 - time / 0.03) * 0.6 : 0;
        const attack = Math.min(1, time / 0.004);
        return (thump + rumble + crack) * attack * level;
      });
    }
    case 'bang': {
      let phase = 0;
      const lpScale = Math.min(1.8, Math.max(0.5, pitch));
      return samples(1.2, (time) => {
        phase += (2 * Math.PI * ((60 + 40 * Math.exp(-time * 8)) * pitch)) / SAMPLE_RATE;
        const thump = Math.sin(phase) * Math.exp(-time * 7) * 0.8;
        const snap = highPass(white()) * Math.exp(-time * 38) * 1.4;
        const tail = lowPass(white(), 0.08 * lpScale) * Math.exp(-time * 4) * 1.6;
        return (thump + snap + tail) * level;
      });
    }
    case 'pop': {
      let phase = 0;
      const tone = (1_400 + noise.nextMod(900)) * pitch;
      const bodyCut = Math.min(0.6, Math.max(0.08, 0.25 * pitch));
      return samples(0.22, (time) => {
        phase += (2 * Math.PI * tone) / SAMPLE_RATE;
        const snap = highPass(white()) * Math.exp(-time * 70) * 1.3;
        const body = lowPass(white(), bodyCut) * Math.exp(-time * 22) * 0.9;
        const ring = Math.sin(phase) * Math.exp(-time * 90) * 0.32;
        return (snap + body + ring) * level;
      });
    }
    case 'crackle': {
      const output = new Float32Array(Math.trunc(0.9 * SAMPLE_RATE));
      const decayDiv = Math.max(8, 18 / pitch);
      for (let i = 0; i < 70; i++) {
        const at = noise.nextMod(output.length - 200);
        const loudness = (0.15 + (0.5 * noise.nextMod(1000)) / 1000) * level;
        const length = 40 + noise.nextMod(90);
        for (let offset = 0; offset < length; offset++) {
          output[at + offset] =
            output[at + offset]! + highPass(white()) * loudness * Math.exp(-offset / decayDiv);
        }
      }
      return output;
    }
    case 'launch': {
      const cut = Math.min(0.75, Math.max(0.12, 0.35 * pitch));
      return samples(0.8, (time) => {
        const swell = Math.min(1, time / 0.08) * Math.exp(-time * 2.8);
        const hiss = highPass(lowPass(white(), cut)) * swell * 0.45;
        const thump = time < 0.06 ? lowPass(white(), 0.05) * (1 - time / 0.06) * 2 : 0;
        return (hiss + thump) * level;
      });
    }
    case 'whistle': {
      let phase = 0;
      const lowNote = (1_200 + noise.nextMod(500)) * pitch;
      return samples(0.75, (time) => {
        const frequency = lowNote + (1_500 * pitch * time) / 0.75 + 40 * Math.sin(2 * Math.PI * 18 * time);
        phase += (2 * Math.PI * frequency) / SAMPLE_RATE;
        const envelope = Math.min(1, time / 0.05) * Math.min(1, (0.75 - time) / 0.1);
        return (Math.sin(phase) * 0.2 + highPass(white()) * 0.05) * envelope * level;
      });
    }
    case 'cannon': {
      let phase = 0;
      return samples(0.9, (time) => {
        phase += (2 * Math.PI * ((180 * Math.exp(-time * 20) + 70) * pitch)) / SAMPLE_RATE;
        const pop =
          Math.sin(phase) * Math.exp(-time * 25) * 0.8 + highPass(white()) * Math.exp(-time * 45) * 0.9;
        const rustle = highPass(white()) * Math.min(1, time / 0.05) * Math.exp(-time * 4.5) * 0.22;
        return (pop + rustle) * level;
      });
    }
    case 'chime': {
      const notes = [1_046.5, 1_318.5, 1_568.0, 2_093.0].map((n) => n * pitch);
      return samples(1.6, (time) => {
        let sum = 0;
        for (let index = 0; index < notes.length; index++) {
          const start = index * 0.07;
          if (time < start) continue;
          const age = time - start;
          const note = notes[index]!;
          sum +=
            (Math.sin(2 * Math.PI * note * age) + 0.3 * Math.sin(2 * Math.PI * note * 2.01 * age)) *
            Math.exp(-age * 3.5) *
            Math.min(1, age / 0.003);
        }
        return sum * 0.11 * level;
      });
    }
    case 'shimmer': {
      const output = new Float32Array(Math.trunc(1.2 * SAMPLE_RATE));
      const half = Math.trunc(output.length / 2);
      const grainLen = Math.trunc(0.35 * SAMPLE_RATE);
      for (let i = 0; i < 14; i++) {
        const at = noise.nextMod(half);
        const note = (2_000 + noise.nextMod(2_400)) * pitch;
        for (let offset = 0; offset < grainLen && at + offset < output.length; offset++) {
          const age = offset / SAMPLE_RATE;
          output[at + offset] =
            output[at + offset]! +
            Math.sin(2 * Math.PI * note * age) *
              Math.exp(-age * 12) *
              Math.min(1, age / 0.002) *
              0.06 *
              level;
        }
      }
      return output;
    }
    case 'swoosh': {
      const brightScale = Math.min(1.8, Math.max(0.45, pitch));
      return samples(0.7, (time) => {
        const swell = Math.min(1, time / 0.12) * Math.exp(-Math.max(0, time - 0.12) * 5);
        const bright = (0.05 + 0.35 * Math.sin(Math.min(time / 0.7, 1) * Math.PI)) * brightScale;
        return highPass(lowPass(white(), bright)) * swell * 0.55 * level;
      });
    }
    case 'breeze': {
      const rate = 0.6 + noise.nextMod(100) / 200;
      const cut = Math.min(0.14, Math.max(0.012, 0.03 * pitch));
      return samples(2.6, (time) => {
        const breath =
          (0.55 + 0.45 * Math.sin(2 * Math.PI * rate * time)) *
          Math.min(1, time / 0.5) *
          Math.min(1, (2.6 - time) / 0.6);
        return lowPass(white(), cut) * breath * 1.4 * level;
      });
    }
    case 'squeeze': {
      let root = 0;
      let fifth = 0;
      return samples(0.8, (time) => {
        root += (2 * Math.PI * 130 * pitch) / SAMPLE_RATE;
        fifth += (2 * Math.PI * 195 * pitch) / SAMPLE_RATE;
        const envelope = Math.sin(Math.min(time / 0.8, 1) * Math.PI);
        return (Math.sin(root) * 0.6 + Math.sin(fifth) * 0.3) * envelope * envelope * 0.5 * level;
      });
    }
    case 'heartbeat': {
      let phase = 0;
      return samples(0.35, (time) => {
        phase += (2 * Math.PI * ((58 - 14 * time) * pitch)) / SAMPLE_RATE;
        const envelope = Math.min(1, time / 0.012) * Math.exp(-time * 16);
        return (Math.sin(phase) * 1.1 + lowPass(white(), 0.02) * 0.6) * envelope * level;
      });
    }
    case 'thunder': {
      const roll = 2.5 + noise.nextMod(100) / 50;
      const cut = Math.min(0.05, Math.max(0.008, 0.018 * pitch));
      return samples(2.4, (time) => {
        const crack = highPass(white()) * Math.exp(-time * 22) * 0.7;
        const rolling = 0.65 + 0.35 * Math.sin(2 * Math.PI * roll * time) * Math.sin(2 * Math.PI * 1.1 * time);
        const rumble = lowPass(white(), cut) * Math.min(1, time / 0.06) * Math.exp(-time * 1.3) * rolling * 4.2;
        return (crack + rumble) * level;
      });
    }
    case 'zap':
      return samples(0.3, (time) => {
        const crack = highPass(white()) * Math.exp(-time * 26) * 1.1;
        const buzz = (Math.sin(2 * Math.PI * 110 * pitch * time) > 0 ? 1 : -1) * Math.exp(-time * 14) * 0.14;
        return (crack + buzz) * level;
      });
    case 'fizz': {
      const output = new Float32Array(Math.trunc(2.4 * SAMPLE_RATE));
      const maxAt = output.length - Math.trunc(0.05 * SAMPLE_RATE);
      const grainLen = Math.trunc(0.04 * SAMPLE_RATE);
      for (let i = 0; i < 60; i++) {
        const at = noise.nextMod(maxAt);
        const note = (700 + noise.nextMod(1_500)) * pitch;
        const fade = 1 - at / output.length;
        for (let offset = 0; offset < grainLen; offset++) {
          const age = offset / SAMPLE_RATE;
          const blip =
            Math.sin(2 * Math.PI * note * (1 + age * 6) * age) *
            Math.exp(-age * 90) *
            Math.min(1, age / 0.001);
          output[at + offset] = output[at + offset]! + blip * fade * 0.16 * level;
        }
      }
      return output;
    }
    case 'clap': {
      const bursts = [0, 0.009, 0.019];
      const bodyCut = Math.min(0.55, Math.max(0.08, 0.2 * pitch));
      return samples(0.35, (time) => {
        let crack = 0;
        for (const start of bursts) {
          if (time >= start) crack += Math.exp(-(time - start) * 130);
        }
        const body = lowPass(white(), bodyCut) * Math.exp(-time * 20) * 0.5;
        return (highPass(white()) * crack * 1.2 + body) * level;
      });
    }
    case 'boing': {
      let phase = 0;
      const base = (130 + noise.nextMod(80)) * pitch;
      return samples(0.5, (time) => {
        const frequency =
          base +
          170 * pitch * (1 - Math.exp(-time * 12)) +
          35 * pitch * Math.sin(2 * Math.PI * 15 * time) * Math.exp(-time * 4);
        phase += (2 * Math.PI * frequency) / SAMPLE_RATE;
        const envelope = Math.min(1, time / 0.006) * Math.exp(-time * 5.5);
        return (Math.sin(phase) + 0.25 * Math.sin(phase * 2)) * envelope * 0.45 * level;
      });
    }
    case 'fanfare': {
      const notes = [
        { start: 0, frequency: 523.3 * pitch, length: 0.16 },
        { start: 0.13, frequency: 659.3 * pitch, length: 0.16 },
        { start: 0.26, frequency: 784 * pitch, length: 0.16 },
        { start: 0.42, frequency: 1_046.5 * pitch, length: 0.9 },
      ];
      return samples(1.45, (time) => {
        let sum = 0;
        for (const note of notes) {
          if (time < note.start) continue;
          const age = time - note.start;
          const envelope =
            Math.min(1, age / 0.025) *
            (age < note.length ? 1 : Math.exp(-(age - note.length) * 9)) *
            (1 + 0.04 * Math.sin(2 * Math.PI * 5.5 * age));
          for (let h = 1; h <= 5; h++) {
            sum += (Math.sin(2 * Math.PI * note.frequency * h * age) / (h * h)) * envelope;
          }
        }
        return sum * 0.11 * level;
      });
    }
    case 'rain': {
      const cut = Math.min(0.65, Math.max(0.15, 0.35 * pitch));
      const output = samples(3.2, (time) => {
        const swell = Math.min(1, time / 0.6) * Math.min(1, (3.2 - time) / 0.8);
        return lowPass(highPass(white()), cut) * swell * 0.32 * level;
      });
      for (let i = 0; i < 26; i++) {
        const at = noise.nextMod(output.length - 2_000);
        const note = (1_800 + noise.nextMod(1_600)) * pitch;
        for (let offset = 0; offset < 1_800; offset++) {
          const age = offset / SAMPLE_RATE;
          output[at + offset] =
            output[at + offset]! + Math.sin(2 * Math.PI * note * age) * Math.exp(-age * 70) * 0.08 * level;
        }
      }
      return output;
    }
    case 'lullaby': {
      const melody: readonly [number, number][] = [
        [0, 783.99 * pitch],
        [0.34, 659.26 * pitch],
        [0.68, 523.25 * pitch],
        [1.02, 587.33 * pitch],
        [1.5, 523.25 * pitch],
      ];
      return samples(2.6, (time) => {
        let sum = 0;
        for (const [start, note] of melody) {
          if (time < start) continue;
          const age = time - start;
          sum +=
            (Math.sin(2 * Math.PI * note * age) + 0.18 * Math.sin(2 * Math.PI * note * 3 * age)) *
            Math.exp(-age * 3.2) *
            Math.min(1, age / 0.004);
        }
        return sum * 0.13 * level;
      });
    }
    case 'clink': {
      const fundamental = (2_200 + noise.nextMod(500)) * pitch;
      return samples(0.65, (time) => {
        const tap = time < 0.005 ? highPass(white()) * (1 - time / 0.005) * 0.45 : 0;
        const attack = Math.min(1, time / 0.002);
        const ring1 = Math.sin(2 * Math.PI * fundamental * time) * Math.exp(-time * 8.5);
        const ring2 = 0.55 * Math.sin(2 * Math.PI * fundamental * 2.76 * time) * Math.exp(-time * 16);
        const ring3 = 0.25 * Math.sin(2 * Math.PI * fundamental * 5.4 * time) * Math.exp(-time * 28);
        return (tap + (ring1 + ring2 + ring3) * attack * 0.26) * level;
      });
    }
    case 'siren': {
      let phase = 0;
      return samples(1.15, (time) => {
        const freq = (750 + 210 * Math.sin(2 * Math.PI * 2.4 * time)) * pitch;
        phase += (2 * Math.PI * freq) / SAMPLE_RATE;
        const envelope = Math.min(1, time / 0.04) * Math.min(1, Math.max(0, (1.15 - time) / 0.18));
        return (Math.sin(phase) + 0.18 * Math.sin(phase * 2)) * envelope * 0.24 * level;
      });
    }
    case 'drumroll': {
      const hitCount = 16;
      const output = new Float32Array(Math.trunc(1.1 * SAMPLE_RATE));
      const hitLen = Math.trunc(0.08 * SAMPLE_RATE);
      for (let hit = 0; hit < hitCount; hit++) {
        const frac = hit / (hitCount - 1);
        const startSec = 0.96 * Math.pow(frac, 0.86);
        const startIdx = Math.trunc(startSec * SAMPLE_RATE);
        const gain = (0.42 + 0.58 * frac) * level;
        for (let offset = 0; offset < hitLen && startIdx + offset < output.length; offset++) {
          const age = offset / SAMPLE_RATE;
          const snare = highPass(white()) * Math.exp(-age * 110) * 0.55;
          const body = Math.sin(2 * Math.PI * 185 * pitch * age) * Math.exp(-age * 45) * 0.35;
          output[startIdx + offset] = output[startIdx + offset]! + (snare + body) * gain;
        }
      }
      return output;
    }
    case 'arcade': {
      const notes = [
        { start: 0.0, freq: 523.25 * pitch, length: 0.1 },
        { start: 0.095, freq: 659.25 * pitch, length: 0.1 },
        { start: 0.19, freq: 783.99 * pitch, length: 0.1 },
        { start: 0.285, freq: 1_046.5 * pitch, length: 0.42 },
      ];
      return samples(0.85, (time) => {
        let sum = 0;
        for (const note of notes) {
          if (time < note.start) continue;
          const age = time - note.start;
          const env =
            Math.min(1, age / 0.004) *
            (age < note.length ? 1 : Math.exp(-(age - note.length) * 14));
          const sine = Math.sin(2 * Math.PI * note.freq * age);
          const square = sine >= 0 ? 1 : -1;
          sum += (0.62 * sine + 0.22 * square) * env;
        }
        return sum * 0.24 * level;
      });
    }
    case 'bell': {
      const fundamental = 587.33 * pitch;
      const partials = [
        { ratio: 0.5, amp: 0.35, decay: 1.4 },
        { ratio: 1.0, amp: 1.0, decay: 2.1 },
        { ratio: 1.183, amp: 0.55, decay: 2.8 },
        { ratio: 1.506, amp: 0.42, decay: 3.6 },
        { ratio: 2.0, amp: 0.48, decay: 4.5 },
        { ratio: 2.514, amp: 0.25, decay: 6.2 },
      ];
      return samples(1.9, (time) => {
        const strike = time < 0.008 ? highPass(white()) * (1 - time / 0.008) * 0.35 : 0;
        const attack = Math.min(1, time / 0.003);
        let sum = 0;
        for (const partial of partials) {
          sum +=
            partial.amp *
            Math.sin(2 * Math.PI * fundamental * partial.ratio * time) *
            Math.exp(-time * partial.decay);
        }
        return (strike + sum * attack * 0.14) * level;
      });
    }
    case 'harp': {
      const notes = [523.25, 587.33, 659.25, 783.99, 880.0, 1_046.5, 1_174.66, 1_318.51, 1_567.98].map(
        (n) => n * pitch,
      );
      return samples(1.75, (time) => {
        let sum = 0;
        for (let idx = 0; idx < notes.length; idx++) {
          const start = idx * 0.055;
          if (time < start) continue;
          const age = time - start;
          const freq = notes[idx]!;
          const env = Math.min(1, age / 0.004) * Math.exp(-age * 2.8);
          sum +=
            (Math.sin(2 * Math.PI * freq * age) +
              0.32 * Math.sin(2 * Math.PI * freq * 2 * age) * Math.exp(-age * 4)) *
            env;
        }
        return sum * 0.085 * level;
      });
    }
    case 'splash': {
      const washScale = Math.min(1.8, Math.max(0.5, pitch));
      return samples(1.5, (time) => {
        const swell = Math.min(1, time / 0.18) * Math.exp(-Math.max(0, time - 0.18) * 2.4);
        const wash = lowPass(white(), (0.06 + 0.22 * Math.exp(-time * 2.5)) * washScale) * swell * 1.4;
        const spray = highPass(white()) * Math.min(1, time / 0.08) * Math.exp(-time * 3.8) * 0.38;
        return (wash + spray) * level;
      });
    }
    case 'fire': {
      const roarCut = Math.min(0.12, Math.max(0.02, 0.045 * pitch));
      const output = samples(1.6, (time) => {
        const env = Math.min(1, time / 0.2) * Math.min(1, Math.max(0, (1.6 - time) / 0.45));
        return lowPass(white(), roarCut) * env * 1.8 * level;
      });
      const maxAt = Math.max(1, output.length - 300);
      for (let i = 0; i < 28; i++) {
        const at = noise.nextMod(maxAt);
        const gain = (0.2 + (0.45 * noise.nextMod(1000)) / 1000) * level;
        for (let offset = 0; offset < 110 && at + offset < output.length; offset++) {
          output[at + offset] =
            output[at + offset]! + highPass(white()) * gain * Math.exp(-offset / 16);
        }
      }
      return output;
    }
    case 'ice': {
      const output = new Float32Array(Math.trunc(1.25 * SAMPLE_RATE));
      const grainLen = Math.trunc(0.28 * SAMPLE_RATE);
      for (let idx = 0; idx < 12; idx++) {
        const at = Math.trunc((idx * 0.045 + noise.nextMod(40) / 1000) * SAMPLE_RATE);
        const freq = (2_400 + noise.nextMod(2_600)) * pitch;
        for (let offset = 0; offset < grainLen && at + offset < output.length; offset++) {
          const age = offset / SAMPLE_RATE;
          const ping =
            (Math.sin(2 * Math.PI * freq * age) + 0.4 * Math.sin(2 * Math.PI * freq * 2.71 * age)) *
            Math.exp(-age * 16) *
            Math.min(1, age / 0.0015);
          output[at + offset] = output[at + offset]! + ping * 0.09 * level;
        }
      }
      return output;
    }
    case 'vortex': {
      let phase1 = 0;
      let phase2 = 0;
      return samples(1.6, (time) => {
        const prog = Math.min(1, time / 1.6);
        const freq = (95 + 165 * Math.sin(prog * Math.PI)) * pitch;
        phase1 += (2 * Math.PI * freq) / SAMPLE_RATE;
        phase2 += (2 * Math.PI * freq * 1.498) / SAMPLE_RATE;
        const env = Math.sin(prog * Math.PI);
        const whoosh = lowPass(white(), 0.03 + 0.1 * env) * env * 1.1;
        const hum = (Math.sin(phase1) * 0.55 + Math.sin(phase2) * 0.25) * env * 0.38;
        return (hum + whoosh) * level;
      });
    }
    case 'applause': {
      const snapCut = Math.min(0.75, Math.max(0.2, 0.42 * pitch));
      const output = new Float32Array(Math.trunc(1.8 * SAMPLE_RATE));
      const maxAt = Math.max(1, output.length - 2_000);
      for (let i = 0; i < 48; i++) {
        const at = noise.nextMod(maxAt);
        const prog = at / output.length;
        const env = Math.sin(prog * Math.PI) * level;
        const gain = (0.18 + (0.32 * noise.nextMod(1000)) / 1000) * env;
        for (let offset = 0; offset < 900 && at + offset < output.length; offset++) {
          const age = offset / SAMPLE_RATE;
          output[at + offset] =
            output[at + offset]! + highPass(lowPass(white(), snapCut)) * Math.exp(-age * 75) * gain;
        }
      }
      return output;
    }
    case 'bubblePop': {
      let phase = 0;
      const startFreq = (320 + noise.nextMod(240)) * pitch;
      return samples(0.18, (time) => {
        const freq = startFreq * (1 + 2.6 * Math.min(1, time / 0.08));
        phase += (2 * Math.PI * freq) / SAMPLE_RATE;
        const env = Math.min(1, time / 0.004) * Math.exp(-time * 28);
        return Math.sin(phase) * env * 0.52 * level;
      });
    }
    case 'sparklePing': {
      const freq = (1_760 + noise.nextMod(600)) * pitch;
      return samples(0.65, (time) => {
        const env = Math.min(1, time / 0.002) * Math.exp(-time * 7.5);
        const tone =
          Math.sin(2 * Math.PI * freq * time) +
          0.35 * Math.sin(2 * Math.PI * freq * 2.0 * time) * Math.exp(-time * 6);
        return tone * env * 0.22 * level;
      });
    }
    case 'honk': {
      let phase = 0;
      const base = 310 * pitch;
      return samples(0.42, (time) => {
        const freq = base * (1 + 0.08 * Math.sin(2 * Math.PI * 9 * time));
        phase += (2 * Math.PI * freq) / SAMPLE_RATE;
        const env = Math.min(1, time / 0.015) * (time < 0.28 ? 1 : Math.exp(-(time - 0.28) * 18));
        const raw =
          Math.sin(phase) +
          0.65 * Math.sin(phase * 2) +
          0.45 * Math.sin(phase * 3) +
          0.25 * Math.sin(phase * 4);
        return raw * env * 0.16 * level;
      });
    }
    case 'glitch': {
      let phase = 0;
      const seedStep = noise.nextMod(7);
      return samples(0.55, (time) => {
        const step = Math.floor(time * 28);
        const freq = (240 + ((step % 5) + seedStep) * 190) * pitch;
        phase += (2 * Math.PI * freq) / SAMPLE_RATE;
        const env = Math.min(1, time / 0.005) * (1 - time / 0.55);
        const bit = Math.sin(phase) >= 0 ? 0.65 : -0.65;
        const tick = highPass(white()) * Math.exp(-time * 18) * 0.22;
        return (bit * env * 0.24 + tick) * level;
      });
    }
    case 'gong': {
      const fundamental = 220 * pitch;
      return samples(2.4, (time) => {
        const attack = Math.min(1, time / 0.04);
        const decay = Math.exp(-time * 1.35);
        const beat = 1 + 0.14 * Math.sin(2 * Math.PI * 2.2 * time);
        const sum =
          Math.sin(2 * Math.PI * fundamental * time) * beat +
          0.42 * Math.sin(2 * Math.PI * fundamental * 2.756 * time) * Math.exp(-time * 2.0) +
          0.18 * Math.sin(2 * Math.PI * fundamental * 5.404 * time) * Math.exp(-time * 3.5);
        return sum * attack * decay * 0.24 * level;
      });
    }
    case 'bassDrop': {
      let phase = 0;
      return samples(1.1, (time) => {
        const freq = (32 + 128 * Math.exp(-time * 9.5)) * pitch;
        phase += (2 * Math.PI * freq) / SAMPLE_RATE;
        const attack = Math.min(1, time / 0.004);
        const body = Math.sin(phase) * Math.exp(-time * 3.2) * 0.95;
        const punch = time < 0.025 ? lowPass(white(), 0.18) * (1 - time / 0.025) * 0.9 : 0;
        return (body * attack + punch) * level;
      });
    }
    case 'windChime': {
      const notes = [1_318.51, 1_567.98, 1_760.0, 2_093.0, 2_349.32, 2_637.02].map((n) => n * pitch);
      const output = new Float32Array(Math.trunc(1.85 * SAMPLE_RATE));
      const maxAt = Math.trunc(0.95 * SAMPLE_RATE);
      const grainLen = Math.trunc(0.75 * SAMPLE_RATE);
      for (let i = 0; i < 8; i++) {
        const at = noise.nextMod(maxAt);
        const freq = notes[noise.nextMod(notes.length)]!;
        for (let offset = 0; offset < grainLen && at + offset < output.length; offset++) {
          const age = offset / SAMPLE_RATE;
          const tone =
            (Math.sin(2 * Math.PI * freq * age) + 0.25 * Math.sin(2 * Math.PI * freq * 2.02 * age)) *
            Math.exp(-age * 5.2) *
            Math.min(1, age / 0.003);
          output[at + offset] = output[at + offset]! + tone * 0.075 * level;
        }
      }
      return output;
    }
    case 'notePluck': {
      const freq = 440 * pitch;
      return samples(1.05, (time) => {
        const attack = Math.min(1, time / 0.003);
        const env = Math.exp(-time * 3.8);
        const body =
          Math.sin(2 * Math.PI * freq * time) +
          0.36 * Math.sin(2 * Math.PI * freq * 2 * time) * Math.exp(-time * 5.5) +
          0.14 * Math.sin(2 * Math.PI * freq * 3 * time) * Math.exp(-time * 9) +
          0.06 * Math.sin(2 * Math.PI * freq * 4.02 * time) * Math.exp(-time * 14);
        const pluck = time < 0.006 ? highPass(white()) * (1 - time / 0.006) * 0.12 : 0;
        return (body * attack * env * 0.24 + pluck) * level;
      });
    }
    case 'padSwell': {
      const root = 220 * pitch;
      return samples(2.2, (time) => {
        const prog = Math.min(1, time / 2.2);
        const env = Math.pow(Math.sin(prog * Math.PI), 1.35);
        const detune = 1 + 0.0035 * Math.sin(2 * Math.PI * 1.4 * time);
        const sum =
          Math.sin(2 * Math.PI * root * time) * 0.45 +
          Math.sin(2 * Math.PI * root * 1.498 * detune * time) * 0.32 +
          Math.sin(2 * Math.PI * root * 2.002 * time) * 0.22 +
          Math.sin(2 * Math.PI * root * 2.5 * time) * 0.1;
        return sum * env * 0.22 * level;
      });
    }
    case 'kissPop': {
      let phase = 0;
      const base = 520 * pitch;
      return samples(0.28, (time) => {
        const freq = base * (1 + 2.8 * Math.exp(-time * 32));
        phase += (2 * Math.PI * freq) / SAMPLE_RATE;
        const pop = Math.sin(phase) * Math.min(1, time / 0.003) * Math.exp(-time * 38) * 0.65;
        const air = time > 0.02 ? highPass(white()) * Math.exp(-(time - 0.02) * 18) * 0.26 : 0;
        return (pop + air) * level;
      });
    }
    case 'snip': {
      return samples(0.32, (time) => {
        const slide = time < 0.08 ? highPass(white()) * (time / 0.08) * 0.32 : 0;
        const snapAge = Math.max(0, time - 0.07);
        const snap = time >= 0.07 ? highPass(white()) * Math.exp(-snapAge * 85) * 1.25 : 0;
        const metal =
          time >= 0.07
            ? (Math.sin(2 * Math.PI * 3_400 * pitch * snapAge) +
                0.5 * Math.sin(2 * Math.PI * 5_650 * pitch * snapAge)) *
              Math.exp(-snapAge * 24) *
              0.24
            : 0;
        return (slide + snap + metal) * level;
      });
    }
    case 'lockClick': {
      return samples(0.34, (time) => {
        const click1 = time < 0.025 ? highPass(white()) * Math.exp(-time * 160) * 0.9 : 0;
        const latchAge = Math.max(0, time - 0.055);
        const click2 = time >= 0.055 ? highPass(white()) * Math.exp(-latchAge * 95) * 1.2 : 0;
        const thump =
          time >= 0.055 ? Math.sin(2 * Math.PI * 160 * pitch * latchAge) * Math.exp(-latchAge * 32) * 0.55 : 0;
        const ring =
          time >= 0.055 ? Math.sin(2 * Math.PI * 2_600 * pitch * latchAge) * Math.exp(-latchAge * 28) * 0.22 : 0;
        return (click1 + click2 + thump + ring) * level;
      });
    }
    case 'steamHiss': {
      const cut = Math.min(0.85, Math.max(0.22, 0.52 * pitch));
      return samples(0.95, (time) => {
        const env = Math.min(1, time / 0.06) * Math.exp(-Math.max(0, time - 0.14) * 3.4);
        const jet = highPass(lowPass(white(), cut)) * env * 0.72;
        const whistle = Math.sin(2 * Math.PI * 1_850 * pitch * time) * env * 0.07;
        return (jet + whistle) * level;
      });
    }
    case 'corkPop': {
      let phase = 0;
      return samples(0.36, (time) => {
        if (time < 0.07) {
          return Math.sin(2 * Math.PI * (680 + (420 * time) / 0.07) * pitch * time) * (time / 0.07) * 0.16 * level;
        }
        const age = time - 0.07;
        const freq = (320 + 780 * Math.exp(-age * 45)) * pitch;
        phase += (2 * Math.PI * freq) / SAMPLE_RATE;
        const thwop = Math.sin(phase) * Math.exp(-age * 24) * 0.9;
        const snap = highPass(white()) * Math.exp(-age * 75) * 0.95;
        return (thwop + snap) * level;
      });
    }
    case 'laughChime': {
      const notes = [523.25, 659.25, 587.33, 783.99, 698.46, 987.77, 1_046.5].map((n) => n * pitch);
      return samples(1.05, (time) => {
        let sum = 0;
        for (let idx = 0; idx < notes.length; idx++) {
          const start = idx * 0.082;
          if (time < start) continue;
          const age = time - start;
          const freq = notes[idx]!;
          const env = Math.min(1, age / 0.003) * Math.exp(-age * 16);
          sum +=
            (Math.sin(2 * Math.PI * freq * age) +
              0.25 * Math.sin(2 * Math.PI * freq * 3.98 * age) * Math.exp(-age * 24)) *
            env;
        }
        return sum * 0.24 * level;
      });
    }
    case 'roar': {
      let phase = 0;
      return samples(1.55, (time) => {
        const prog = Math.min(1, time / 1.55);
        const env = Math.pow(Math.sin(prog * Math.PI), 0.7);
        const freq = (78 + 46 * Math.sin(prog * Math.PI) + 12 * Math.sin(2 * Math.PI * 22 * time)) * pitch;
        phase += (2 * Math.PI * freq) / SAMPLE_RATE;
        const growl = (Math.sin(phase) + 0.55 * Math.sin(phase * 1.5) + 0.35 * Math.sin(phase * 2.02)) * 0.28;
        const breath = lowPass(white(), 0.08 + 0.16 * env) * env * 1.6;
        return (growl * env + breath) * level;
      });
    }
    case 'flutter': {
      const output = new Float32Array(Math.trunc(0.95 * SAMPLE_RATE));
      const flaps = 7;
      const len = Math.trunc(0.085 * SAMPLE_RATE);
      const cut = Math.min(0.6, Math.max(0.15, 0.26 * pitch));
      for (let idx = 0; idx < flaps; idx++) {
        const startSec = idx * 0.105 + noise.nextMod(20) / 1000;
        const startIdx = Math.trunc(startSec * SAMPLE_RATE);
        for (let offset = 0; offset < len && startIdx + offset < output.length; offset++) {
          const age = offset / SAMPLE_RATE;
          const env = Math.sin(Math.min(1, age / 0.085) * Math.PI) * (0.65 + (0.35 * idx) / flaps);
          output[startIdx + offset] =
            output[startIdx + offset]! + highPass(lowPass(white(), cut)) * env * 0.45 * level;
        }
      }
      return output;
    }
    case 'discoBeat': {
      const beatDur = 60 / 122;
      const output = new Float32Array(Math.trunc(2.1 * SAMPLE_RATE));
      const len = Math.trunc(0.32 * SAMPLE_RATE);
      for (let step = 0; step < 4; step++) {
        const startIdx = Math.trunc(step * beatDur * SAMPLE_RATE);
        let kPhase = 0;
        const bassFreq = (step % 2 === 0 ? 110 : 146.83) * pitch;
        for (let offset = 0; offset < len && startIdx + offset < output.length; offset++) {
          const age = offset / SAMPLE_RATE;
          const kFreq = (48 + 115 * Math.exp(-age * 28)) * pitch;
          kPhase += (2 * Math.PI * kFreq) / SAMPLE_RATE;
          const kick = Math.sin(kPhase) * Math.exp(-age * 11) * 0.72;
          const hatAge = age - beatDur * 0.5;
          const hat = hatAge >= 0 ? highPass(white()) * Math.exp(-hatAge * 65) * 0.34 : 0;
          const bass = Math.sin(2 * Math.PI * bassFreq * age) * Math.exp(-age * 7.5) * 0.28;
          output[startIdx + offset] = output[startIdx + offset]! + (kick + hat + bass) * level;
        }
      }
      return output;
    }
    case 'cameraSnap': {
      return samples(0.26, (time) => {
        const click1 = time < 0.018 ? highPass(white()) * Math.exp(-time * 180) * 1.15 : 0;
        const age2 = Math.max(0, time - 0.042);
        const click2 = time >= 0.042 ? highPass(white()) * Math.exp(-age2 * 140) * 0.85 : 0;
        const mech = Math.sin(2 * Math.PI * 920 * pitch * time) * Math.exp(-time * 42) * 0.26;
        return (click1 + click2 + mech) * level;
      });
    }
    case 'crystalChoir': {
      const root = 880 * pitch;
      const ratios = [1.0, 1.25, 1.5, 2.0];
      return samples(2.0, (time) => {
        const prog = Math.min(1, time / 2.0);
        const env = Math.min(1, time / 0.14) * Math.pow(1 - prog, 1.25);
        let sum = 0;
        for (let idx = 0; idx < ratios.length; idx++) {
          const beat = 1 + 0.12 * Math.sin(2 * Math.PI * (1.8 + idx * 0.6) * time);
          sum += (Math.sin(2 * Math.PI * root * ratios[idx]! * time) * beat) / (1 + idx * 0.35);
        }
        return sum * env * 0.14 * level;
      });
    }
  }
}

export function renderEffectAudioChannels(
  cues: readonly Cue[],
  duration: number,
  space: AcousticSpace = 'outdoor',
): { left: Float32Array; right: Float32Array } {
  const frames = Math.max(1, Math.trunc((duration + 0.45) * SAMPLE_RATE));
  const left = new Float32Array(frames);
  const right = new Float32Array(frames);

  for (const cue of cues) {
    const noise = new SplitMix(cue.variation);
    const voice = synthesizeVoice(cue, noise);
    const start = Math.trunc(cue.time * SAMPLE_RATE);
    const angle = ((cue.pan * 0.72 + 1) * Math.PI) / 4;
    const gainLeft = Math.cos(angle);
    const gainRight = Math.sin(angle);
    for (let index = 0; index < voice.length && start + index < frames; index++) {
      left[start + index] = left[start + index]! + voice[index]! * gainLeft;
      right[start + index] = right[start + index]! + voice[index]! * gainRight;
    }
  }

  if (space === 'intimate') {
    echo(left, [0.031, 0.067], [0.12, 0.06], 0.35);
    echo(right, [0.037, 0.073], [0.12, 0.06], 0.35);
  } else if (space === 'studio') {
    echo(left, [0.043, 0.089], [0.14, 0.08], 0.42);
    echo(right, [0.049, 0.097], [0.14, 0.08], 0.42);
  } else if (space === 'cathedral') {
    echo(left, [0.079, 0.143, 0.229, 0.347], [0.26, 0.2, 0.14, 0.09], 0.22);
    echo(right, [0.089, 0.163, 0.257, 0.373], [0.26, 0.2, 0.14, 0.09], 0.22);
  } else {
    echo(left, [0.093, 0.151, 0.237], [0.22, 0.15, 0.09], 0.25);
    echo(right, [0.107, 0.173, 0.211], [0.22, 0.15, 0.09], 0.25);
  }

  for (let i = 0; i < frames; i++) {
    left[i] = Math.tanh(left[i]! * 1.1) * 0.8;
    right[i] = Math.tanh(right[i]! * 1.1) * 0.8;
  }
  return { left, right };
}

let sharedAudioCtx: AudioContext | null = null;

function getAudioContext(): AudioContext | null {
  if (typeof window === 'undefined') return null;
  const Ctor =
    window.AudioContext ??
    (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
  if (!Ctor) return null;
  if (!sharedAudioCtx) {
    try {
      sharedAudioCtx = new Ctor({ sampleRate: SAMPLE_RATE });
    } catch {
      try {
        sharedAudioCtx = new Ctor();
      } catch {
        return null;
      }
    }
  }
  return sharedAudioCtx;
}

export interface EffectAudioHandle {
  play: () => void;
  stop: () => void;
}

export function createEffectAudio(script: EffectScript): EffectAudioHandle | null {
  if (script.cues.length === 0 || script.duration <= 0) return null;
  const ctx = getAudioContext();
  if (!ctx) return null;

  const { left, right } = renderEffectAudioChannels(
    script.cues,
    script.duration,
    script.acousticSpace,
  );
  const buffer = ctx.createBuffer(2, left.length, SAMPLE_RATE);
  buffer.copyToChannel(left as Float32Array<ArrayBuffer>, 0);
  buffer.copyToChannel(right as Float32Array<ArrayBuffer>, 1);

  let source: AudioBufferSourceNode | null = null;
  let stopped = false;

  return {
    play() {
      if (stopped) return;
      if (ctx.state === 'suspended') {
        void ctx.resume().catch(() => {});
      }
      try {
        source = ctx.createBufferSource();
        source.buffer = buffer;
        source.connect(ctx.destination);
        source.start();
      } catch {
        // Autoplay policy or context error: fail silently.
      }
    },
    stop() {
      stopped = true;
      if (source) {
        try {
          source.stop();
          source.disconnect();
        } catch {
          // Already stopped.
        }
        source = null;
      }
    },
  };
}
