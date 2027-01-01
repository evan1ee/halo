export declare function wasi(files: Map<string, Uint8Array>, memory: () => WebAssembly.Memory): Record<string, (...args: any[]) => number>;
