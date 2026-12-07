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

-- Wispr Flow may create its original pill while recording. Keep it invisible
-- until the AppImage bridge can close it without interrupting dictation.
hl.window_rule({
    match = { class = "^wispr-flow$", initial_title = "^Flow Status Indicator$" },
    opacity = "0 override 0 override 0 override",
    no_initial_focus = true,
    no_focus = true,
    no_shadow = true,
    no_blur = true,
    no_anim = true,
})

-- The recording renderer animates the glow inside its Wayland surface.
hl.layer_rule({
    match = { namespace = "^superwhisper-edge-glow$" },
    no_anim = true,
})

-- Wispr Flow reads F6 from the input device. Consume it for focused clients.
hl.bind("F6", hl.dsp.exec_cmd("/usr/bin/true"), {
    description = "Wispr Flow push-to-talk",
})

-- Start the installed AppImage at login without opening its main window.
hl.on("hyprland.start", function()
    hl.exec_cmd([[
        wispr_app="${XDG_DATA_HOME:-$HOME/.local/share}/wispr-flow/Wispr-Flow-Edge-Glow.AppImage"
        if [ -x "$wispr_app" ]; then
            exec "$wispr_app" --hidden
        fi
    ]])
end)
