import type { Engine } from "./engine.ts";
import type { Renderer, RendererOptions } from "./renderer-types.ts";
export type { Renderer, RendererBackend, RendererOptions } from "./renderer-types.ts";
export declare function selectRenderer<T>(options: RendererOptions | undefined, webgpu: () => Promise<T>, webgl2: () => Promise<T>): Promise<T>;
export declare function createRenderer(canvas: HTMLCanvasElement, engine: Engine, shaders: URL, options?: RendererOptions): Promise<Renderer>;
export declare function createWebGPURenderer(canvas: HTMLCanvasElement, engine: Engine, shaders: URL): Promise<Renderer>;
