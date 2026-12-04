# Wispr Flow Glow

To install the standalone AppImage on an already-stowed machine:

```bash
~/.local/bin/install-wispr-flow-glow /path/to/wispr-flow-edge-glow.AppImage
```

For a fresh setup, run `WISPR_FLOW_APPIMAGE=/path/to/wispr-flow-edge-glow.AppImage bash setup.sh`.
The bundled variant gets its renderer from the AppImage.

To install the bridge for the individually installed apps, answer yes to the Wispr Flow prompt in
`bash setup.sh`. For dotfiles that are already stowed, run
`~/.local/bin/install-wispr-flow-glow`.

Launch Wispr Flow from the app launcher and complete its sign-in and shortcut
setup. Superwhisper also has its own dictation shortcut, so use different
shortcuts if both apps are active.

Hyprland starts the bridge at login. Wispr Flow handles dictation and text
insertion. The locally installed Superwhisper indicator renders the glow
using the Caelestia theme. The bridge measures microphone levels during
Wispr Flow dictation without storing or sending microphone audio.
Each application is installed from its own distribution.

The integration uses Wispr Flow's launcher log and Superwhisper's indicator
protocol. If an app update breaks the glow, check
`quickshell log -c wispr-flow-glow`. For input or paste issues, run
`wispr-flow --doctor`.
