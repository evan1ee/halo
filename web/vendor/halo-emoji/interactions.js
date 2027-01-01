export function createGestureTracker(onGesture) {
    let press;
    return {
        down(x, y, nowMs) {
            press = { startMs: nowMs, startX: x, startY: y, lastX: x, lastY: y, lastMs: nowMs, lastDragMs: -Infinity, dragged: false };
        },
        move(x, y, nowMs) {
            if (!press)
                return;
            const moved = Math.hypot(x - press.startX, y - press.startY);
            if (moved > 10) {
                press.dragged = true;
                if (nowMs - press.lastDragMs > 60) {
                    const dt = Math.max((nowMs - press.lastMs) / 1000, 0.008);
                    const speed = Math.hypot(x - press.lastX, y - press.lastY) / dt;
                    onGesture({ kind: "drag", x, y, strength: Math.min(1, Math.max(0.2, speed / 1500)) });
                    press.lastDragMs = nowMs;
                }
            }
            press.lastX = x;
            press.lastY = y;
            press.lastMs = nowMs;
        },
        up(x, y, nowMs) {
            const current = press;
            press = undefined;
            if (!current || current.dragged)
                return;
            const heldS = (nowMs - current.startMs) / 1000;
            if (heldS >= 0.35) {
                onGesture({ kind: "longPress", x, y, strength: Math.min(1, Math.max(0.2, heldS / 1.2)) });
            }
            else {
                onGesture({ kind: "tap", x, y, strength: 0.6 });
            }
        },
        cancel() {
            press = undefined;
        },
    };
}
