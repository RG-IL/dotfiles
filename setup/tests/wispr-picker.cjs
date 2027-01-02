const assert = require("node:assert/strict");
const {EventEmitter} = require("node:events");
const vm = require("node:vm");
const fs = require("node:fs");

const stdin = new EventEmitter();
let pointer = {x: -300, y: 410};
const screen = {
    getCursorScreenPoint: () => ({x: 0, y: 0}),
    getDisplayNearestPoint: p => {
        assert.equal(p.x, -300);
        assert.equal(p.y, 410);
        return {workArea: {x: -1600, y: 40, width: 1600, height: 900}};
    }
};
const win = new EventEmitter();
let visible = false;
const original = {
    show: () => visible = true,
    showInactive: () => visible = true,
    hide: () => visible = false
};
const script = fs.readFileSync(__dirname + "/../wispr-picker.js", "utf8");
const geometry = vm.runInNewContext(script + "\n" + fs.readFileSync(0, "utf8") + "\nwisprPickerGeometry", {
    process: {env: {WISPR_GLOW_PIPE: "1", HYPRLAND_INSTANCE_SIGNATURE: "test"}, stdin},
    require: name => {
        if (name === "electron") return {screen};
        assert.equal(name, "node:child_process");
        return {execFileSync(cmd, args, options) {
            assert.equal(cmd, "hyprctl");
            assert.equal(args.join(" "), "-j cursorpos");
            assert.equal(options.timeout, 250);
            if (!pointer) throw Error("timeout");
            return JSON.stringify(pointer);
        }};
    },
    original, win
});
win.show();
assert.equal(visible, true); // no renderer yet
stdin.emit("data", Buffer.from("1"));
assert.equal(visible, false);
win.showInactive();
assert.equal(visible, false);
const picker = geometry.toPicker({screenX: 11, screenY: 12, hoverKeepOpenRect: {x: 3, y: 4}}, win);
assert.equal(picker.wisprPickerUsesCompositorPosition, true);
assert.equal(picker.screenX, -800);
assert.equal(picker.screenY, 924);
assert.equal(picker.hoverKeepOpenRect.x, -808);
const cursor = geometry.toStatus({x: -800, y: 924}, win);
assert.equal(cursor.x, 11);
assert.equal(cursor.y, 12);
const fallback = screen.getCursorScreenPoint();
pointer = {x: "bad"};
assert.equal(geometry.cursorPoint(fallback), fallback);
pointer = null;
assert.equal(geometry.cursorPoint(fallback), fallback);
stdin.emit("end");
assert.equal(visible, true); // restore without waiting for another renderer report
win.getBounds = () => ({x: 30, y: 60});
assert.equal(geometry.toPicker({screenX: 11}, win).screenX, 41);
