import type { Engine } from "./engine.ts";
import type { Renderer } from "./renderer-types.ts";
export declare function createWebGL2Renderer(canvas: HTMLCanvasElement, engine: Engine, shaders: URL): Promise<Renderer>;
