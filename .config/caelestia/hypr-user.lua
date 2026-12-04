-- Universal copy/paste, works in terminals and GUI apps alike
hl.bind("SUPER + C", hl.dsp.send_shortcut({ mods = "CTRL", key = "Insert" }), { description = "Universal copy" })
hl.unbind("SUPER + V")
hl.bind("SUPER + V", hl.dsp.send_shortcut({ mods = "SHIFT", key = "Insert" }), { description = "Universal paste" })
hl.unbind("SUPER + D")
hl.bind("SUPER + D", hl.dsp.exec_cmd("caelestia shell drawers toggle dashboard"), { description = "opens dashboard" })

-- Spotify on native Wayland reports a lowercase class, so route it to the music
-- workspace here (the dots' rule only matches the X11 "Spotify" class)
hl.window_rule({ match = { class = "spotify" }, workspace = "special:music" })

-- XWayland apps (Steam etc): render at native 1440p instead of being
-- stretched by the 1.07 desktop scale, keeps them pixel-crisp
hl.config({ xwayland = { force_zero_scaling = true } })

-- Only hide the Wispr Flow pill when both installed apps can supply the glow.
local data_home = os.getenv("XDG_DATA_HOME") or os.getenv("HOME") .. "/.local/share"
local wispr_launcher = io.open("/usr/bin/wispr-flow")
local glow_renderer = io.open(data_home .. "/superwhisper/app/current/bin/superwhisper-indicator")
local integrated_wispr = io.open(data_home .. "/wispr-flow/Wispr-Flow-Edge-Glow.AppImage")
if wispr_launcher and glow_renderer and not integrated_wispr then
    hl.window_rule({
        match = { class = "^wispr-flow$", initial_title = "^Flow Status Indicator$" },
        workspace = "special:wispr-flow-status silent",
        no_initial_focus = true,
        no_focus = true,
        opacity = "0 override",
        no_shadow = true,
        no_blur = true,
    })

    hl.on("hyprland.start", function()
        hl.exec_cmd("/usr/bin/quickshell -n -d -c wispr-flow-glow")
    end)
end
if wispr_launcher then wispr_launcher:close() end
if glow_renderer then glow_renderer:close() end
if integrated_wispr then integrated_wispr:close() end
