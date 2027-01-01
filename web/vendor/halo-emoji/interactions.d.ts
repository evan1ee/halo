export type GestureKind = "tap" | "longPress" | "drag";
export interface GestureEvent {
    kind: GestureKind;
    x: number;
    y: number;
    strength: number;
}
export declare function createGestureTracker(onGesture: (event: GestureEvent) => void): {
    down(x: number, y: number, nowMs: number): void;
    move(x: number, y: number, nowMs: number): void;
    up(x: number, y: number, nowMs: number): void;
    cancel(): void;
};
