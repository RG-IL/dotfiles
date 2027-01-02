"""Adapt the Linux port's Wayland picker wrappers to Hyprland coordinates."""
from pathlib import Path
import re
import subprocess
import sys


def suppress_native_pill(source):
    # Preserve the renderer's last surface report so recovery needs no new IPC.
    attach = "state.reconcile = reconcile;"
    visible = "const visible = state.wanted && state.surface;"
    if source.count(attach) != 1 or source.count(visible) != 1 or source.count("if (state.surface) return original.") != 2:
        sys.exit("Unexpected status visibility handler")
    return (source.replace(attach, attach + " wisprGlow.watch(win, reconcile);")
            .replace(visible, "const visible = state.wanted && state.surface && !wisprGlow.active;")
            .replace("if (state.surface) return original.", "if (state.surface && !wisprGlow.active) return original."))


def picker_displays(source):
    # The port chooses a display both when creating and reusing the menu.
    title = source.index('title:"Flow Context Menu"')
    start = source.rindex(".getDisplayNearestPoint(", 0, title)
    end = source.index(".contextMenuScreenId", title)
    region, count = re.subn(
        r"(\.getDisplayNearestPoint\()(\(0,[\w$]+\.[\w$]+\)\(\))\)",
        r"\1wisprPickerGeometry.cursorPoint(\2))", source[start:end])
    if count != 2:
        sys.exit(f"Unexpected picker display lookup count {count}")
    return source[:start] + region + source[end:]


def main_bundle(source):
    source = picker_displays(source)
    source = suppress_native_pill(source)
    # Replace only the port's existing getBounds wrappers, keeping its Wayland gate.
    prefix = "/*WISPR_LINUX_PICKER_ANCHOR*/"
    for method, transform, expected in (
        ("toPicker", "{...p,screenX:(p.screenX??0)+b.x,screenY:(p.screenY??0)+b.y}", 3),
        ("toStatus", "{x:p.x-b.x,y:p.y-b.y}", 2),
    ):
        head = prefix + "(((p,b)=>b&&p?" + transform + ":p)("
        pattern = re.escape(head) + r'([^;]{1,320}?)\?\.getBounds\(\)\)\)'
        source, count = re.subn(pattern, prefix + "(wisprPickerGeometry." + method + r"(\1))", source)
        if count != expected:
            sys.exit(f"Unexpected {method} wrapper count {count}")
    return Path(__file__).with_suffix(".js").read_text() + source


def status(source):
    marker = "WISPR_LINUX_PICKER_ORIGIN"
    identifier = r"[\w$]+"
    channels = (
        "ShowAutoPolishPicker",
        "ShowExtensionContextMenu", "ShowShortcutJoinDrawer",
    )

    for channel in channels:
        if channel == "ShowExtensionContextMenu":
            pattern = rf"(\.{channel},!1,)({identifier})(?=\))"
            replacement = rf"\1/*{marker}*/{{...\2,wisprStatusOrigin:{{x:window.screenX,y:window.screenY}}}}"
        else:
            pattern = rf"(\.{channel},![01],\{{)(?=screenX:)"
            replacement = rf"\1/*{marker}*/wisprStatusOrigin:{{x:window.screenX,y:window.screenY}},"
        source, count = re.subn(pattern, replacement, source)
        if count != 1:
            sys.exit(f"ERROR: expected one status renderer {channel} call, found {count}")


    return source


def placement(source):
    marker = "WISPR_LINUX_PICKER_PLACEMENT"
    ident = r"[\w$]+"
    quote = r"""["'`]"""
    flag = "wisprPickerUsesCompositorPosition"

    def inject(pattern, replacement, label):
        nonlocal source
        source, count = re.subn(pattern, replacement, source)
        if count != 1:
            sys.exit(f"ERROR: expected one context menu {label}, found {count}")

    for channel in ("ShowAutoPolishPicker", "ShowShortcutJoinDrawer"):
        inject(
            rf"(\.{channel},(?P<p>{ident})=>\{{)(?=[^{{]*\{{x:(?P=p)\.screenX,y:(?P=p)\.screenY)",
            lambda m: f"{m[1]}{flag}={m['p']}.{flag}===true;",
            channel,
        )

    # The extension bubble renders separately and has the payload in scope.
    inject(
        rf"(const\s*\{{x:(?P<x>{ident}),y:(?P<y>{ident})\}}=\(0,{ident}\.{ident}\)"
        rf"\(\{{x:(?P<p>{ident})\.screenX,y:(?P=p)\.screenY\}}\);[^;]{{0,200}}"
        rf"\.extensionContextMenuAnchor,style:\(0,{ident}\.{ident}\)\({ident},(?P=x),(?P=y))(?=\))",
        lambda m: f"{m[1]},undefined,{m['p']}.{flag}===true",
        "extension bubble placement",
    )

    inject(
        rf"((?:const |,){ident}=\((?P<edge>{ident}),(?P<x>{ident}),(?P<y>{ident}),(?P<width>{ident}))"
        rf"\)=>\{{(?=if\({quote}bottom{quote}===(?P=edge)\)\{{if\(null==(?P=x)\)return;)",
        lambda m: f"""{m[1]},useActual={flag})=>{{
    /*{marker}*/
    if (useActual && Number.isFinite({m['x']}) && Number.isFinite({m['y']})) {{
      const gap = 8;
      const center = {m['x']};
      const top = {m['y']};
      const halfWidth = ({m['width']} ?? 0) / 2 + gap;
      if ({m['edge']} === "bottom") {{
        return {{
          left: `clamp(${{halfWidth}}px, ${{center}}px, calc(100vw - ${{halfWidth}}px))`,
          bottom: `max(${{gap}}px, calc(100vh - ${{top}}px + ${{gap}}px))`
        }};
      }}
      return {m['edge']} === "right"
        ? {{ left: "auto", right: `max(${{gap}}px, calc(100vw - ${{center}}px + ${{gap}}px))`, top }}
        : {{ right: "auto", left: center + gap, top }};
    }}
    """,
        "dock placement function",
    )


    return f"let {flag}=false;\n" + source


if __name__ == "__main__":
    root = Path(sys.argv[1]) / ".webpack"
    for folder, patch in (("main", main_bundle), ("renderer/status", status),
                          ("renderer/contextMenu", placement)):
        path = root / folder / "index.js"
        path.write_text(patch(path.read_text()))
        subprocess.run(["node", "--check", path], check=True)
