// Injected into Electron’s main bundle by wispr-picker.py.
const wisprPickerGeometry = (() => {
    const rendererOrigins = new WeakMap();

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
        toPicker(payload, window) {
            if (!payload || typeof payload !== "object") return payload;
            const { wisprStatusOrigin: origin, ...picker } = payload;
            if (!window) return picker;
            const source = Number.isFinite(origin?.x) && Number.isFinite(origin?.y)
                ? origin : { x: 0, y: 0 };
            rendererOrigins.set(window, source);
            const actual = hyprlandPosition();
            const bounds = actual ?? window.getBounds();
            const offset = { x: bounds.x - source.x, y: bounds.y - source.y };
            picker.wisprPickerUsesCompositorPosition = actual !== null;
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
            const offset = delta(window, rendererOrigins.get(window) ?? { x: 0, y: 0 });
            return { x: cursor.x - offset.x, y: cursor.y - offset.y };
        }
    };
})();
