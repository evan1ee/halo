import { createHaloEmojiPlayer, loadEngine, type HaloEmojiPlayer, type HaloEmojiPlayerState } from '../../../vendor/halo-emoji/index.js';
import manifest from '../../../vendor/halo-emoji/manifest.json';

/**
 * The Halo Emoji engine iOS runs (halo-emoji, compiled to WebAssembly) and the canvas it draws on.
 * `vendor/halo-emoji` is its code and `public/halo-emoji` its engine, recipes and shaders; both are written by halo-emoji's
 * `npm run pack:host` and never edited here.
 */
export interface HaloEmojiStage {
  canvas: HTMLCanvasElement;
  player: HaloEmojiPlayer;
  /** Called on each drawn frame and whenever playing starts or stops. */
  onState: ((state: HaloEmojiPlayerState) => void) | null;
  onLost: (() => void) | null;
}

const MAX_IDLE = 2;
const idle: HaloEmojiStage[] = [];
let warming: Promise<void> | null = null;

export function prefersReducedMotion(): boolean {
  if (typeof window === 'undefined') return false;
  if (document.documentElement.dataset.reduceMotion === 'true') return true;
  return window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
}

/** The engine is kept compressed; some servers have already unpacked a `.gz` by the time it gets here. */
export async function unpackEngine(response: Response): Promise<Response> {
  const bytes = new Uint8Array(await response.arrayBuffer());
  const packed = bytes[0] === 0x1f && bytes[1] === 0x8b;
  const body = packed ? new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip')) : bytes;
  return new Response(body, { headers: { 'content-type': 'application/wasm' } });
}

async function load(url: URL): Promise<Response> {
  if (!url.pathname.endsWith('.wasm')) return fetch(url);
  const response = await fetch(`${url.href}.gz`);
  return response.ok ? unpackEngine(response) : response;
}

/** The folder is named after its contents, so a browser never pairs this code with an engine it kept from before. */
function assets(): URL {
  return new URL(`${import.meta.env.BASE_URL}halo-emoji/${manifest.digest}/`, window.location.origin);
}

/** The catalogue recipe the engine plays for `effect`. */
export async function recipeAsset(effect: string): Promise<unknown> {
  const response = await fetch(new URL(`res/CatalogueV5/${encodeURIComponent(effect)}.v5.json`, assets()));
  if (!response.ok) throw new Error(`recipe ${effect}: ${response.status}`);
  return response.json();
}

async function createStage(): Promise<HaloEmojiStage> {
  const base = assets();
  const canvas = document.createElement('canvas');
  // Out of the layout: its pixels must never size the box whose size sets them.
  canvas.style.cssText = 'position:absolute;inset:0;width:100%;height:100%';
  const stage: Partial<HaloEmojiStage> & Pick<HaloEmojiStage, 'onState' | 'onLost'> = { canvas, onState: null, onLost: null };
  stage.player = await createHaloEmojiPlayer({
    canvas,
    engine: await loadEngine(base, load),
    shadersURL: new URL('shaders/', base),
    systemReducedMotion: prefersReducedMotion,
    onStateChange: (state) => stage.onState?.(state),
    onContextLost: () => stage.onLost?.(),
  });
  return stage as HaloEmojiStage;
}

/** A stage of one's own until it is returned: an engine holds one show at a time. */
export async function takeStage(): Promise<HaloEmojiStage> {
  // A card warms the engine up and may play at once: that is one engine to load, not two.
  if (idle.length === 0 && warming) await warming;
  return idle.pop() ?? createStage();
}

/** `ringOutMs`: the picture ended by itself, and its sound may finish in its room first. */
export function returnStage(stage: HaloEmojiStage, ringOutMs = 0): void {
  stage.onState = null;
  stage.onLost = null;
  stage.canvas.remove();
  if (ringOutMs > 0) window.setTimeout(() => settle(stage), ringOutMs);
  else settle(stage);
}

function settle(stage: HaloEmojiStage): void {
  stage.player.stop();
  stage.player.setSoundEnabled(false);
  if (stage.player.getState().contextLost || idle.length >= MAX_IDLE) stage.player.dispose();
  else idle.push(stage);
}

/** Gets the engine ready before the first show, so that it starts on time. */
export function warmUpStage(): void {
  if (idle.length > 0 || warming || typeof WebAssembly === 'undefined') return;
  warming = createStage()
    .then((stage) => returnStage(stage), () => {
      // Offline or no GPU: the show itself reports it.
    })
    .finally(() => {
      warming = null;
    });
}
