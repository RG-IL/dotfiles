// Injected into Electron’s main bundle by wispr-picker.py.
const wisprGlow = (() => {
    const listeners = new Set();
    let active = false;
    function change(value) {
        if (active === value) return;
        active = value;
        for (const reconcile of listeners) reconcile();
    }
    if (process.env.WISPR_GLOW_PIPE === "1") {
        process.stdin.once("data", chunk => change(chunk.toString() === "1"));
        for (const event of ["end", "close", "error"])
            process.stdin.once(event, () => change(false));
    }
    return {
        get active() { return active; },
        watch(win, reconcile) {
            listeners.add(reconcile);
            win.once("closed", () => listeners.delete(reconcile));
        }
    };
})();

const wisprPickerGeometry = (() => {
    const rendererOrigins = new WeakMap();
    const glowOffsets = new WeakMap();

    // Native Wayland may report (0, 0) to Electron. Use the compositor's
    // logical coordinates for both the context window and its picker.
    function cursorPoint(fallback) {
        if (wisprGlow.active && process.env.HYPRLAND_INSTANCE_SIGNATURE) {
            try {
                const point = JSON.parse(require("node:child_process").execFileSync(
                    "hyprctl", ["-j", "cursorpos"], { encoding: "utf8", timeout: 250 }
                ));
                if (Number.isFinite(point?.x) && Number.isFinite(point?.y)) return point;
            } catch {
                // Keep the port's original selection when Hyprland is unavailable.
            }
        }
        return fallback;
    }

    function hyprlandPosition() {
        if (!process.env.HYPRLAND_INSTANCE_SIGNATURE) return null;

        try {
            const clients = JSON.parse(require("node:child_process").execFileSync(
                "hyprctl", ["-j", "clients"], { encoding: "utf8", timeout: 250 }
            ));
            const pills = clients.filter(client =>
                client.pid === process.pid && client.mapped && !client.hidden &&
                !client.xwayland && ["Flow Status Indicator", "Status"].includes(client.initialTitle)
            );
            if (pills.length === 1 && pills[0].at?.length === 2 &&
                pills[0].at.every(Number.isFinite)) {
                return { x: pills[0].at[0], y: pills[0].at[1] };
            }
        } catch {
            // Fall back to Electron when the compositor query is unavailable.
        }
        return null;
    }

    function delta(window, origin) {
        const actual = hyprlandPosition() ?? window.getBounds();
        return { x: actual.x - origin.x, y: actual.y - origin.y };
    }

    return {
        cursorPoint,
        toPicker(payload, window) {
            if (!payload || typeof payload !== "object") return payload;
            const { wisprStatusOrigin: origin, ...picker } = payload;
            if (!window) return picker;
            const source = Number.isFinite(origin?.x) && Number.isFinite(origin?.y)
                ? origin : { x: 0, y: 0 };
            rendererOrigins.set(window, source);
            let offset;
            if (wisprGlow.active) {
                // The hidden Status window has no compositor coordinates. Use
                // logical pixels on the pointer's display, including its origin.
                const { screen } = require("electron");
                const area = screen.getDisplayNearestPoint(cursorPoint(screen.getCursorScreenPoint())).workArea;
                offset = {
                    x: Math.round(area.x + area.width / 2) - (picker.screenX ?? 0),
                    y: area.y + area.height - 16 - (picker.screenY ?? 0)
                };
                glowOffsets.set(window, offset);
                picker.wisprPickerUsesCompositorPosition = true;
            } else {
                glowOffsets.delete(window);
                const actual = hyprlandPosition();
                const bounds = actual ?? window.getBounds();
                offset = { x: bounds.x - source.x, y: bounds.y - source.y };
                picker.wisprPickerUsesCompositorPosition = actual !== null;
            }
            picker.screenX = (picker.screenX ?? 0) + offset.x;
            picker.screenY = (picker.screenY ?? 0) + offset.y;
            if (picker.hoverKeepOpenRect) {
                const rect = picker.hoverKeepOpenRect;
                picker.hoverKeepOpenRect = {
                    ...rect, x: rect.x + offset.x, y: rect.y + offset.y
                };
            }
            return picker;
        },

        toStatus(cursor, window) {
            if (!cursor || !window) return cursor;
            const offset = glowOffsets.get(window) ?? delta(window, rendererOrigins.get(window) ?? { x: 0, y: 0 });
            return { x: cursor.x - offset.x, y: cursor.y - offset.y };
        }
    };
})();
