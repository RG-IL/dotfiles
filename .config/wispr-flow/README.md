# Wispr Flow AppImage

`bash setup.sh` installs Wispr Flow with the recording glow. It verifies the
downloads from [srivasv’s Linux releases](https://github.com/srivasv/wispr-flow-linux/releases) and Superwhisper, then builds the AppImage
locally with the bridge in these dotfiles. Your first launch still needs your
Wispr Flow sign-in and dictation shortcut.

On an already-stowed machine, run:

```bash
~/.local/bin/install-wispr-flow-glow
```

To reuse an existing glow-enabled AppImage, pass it to the installer:

```bash
~/.local/bin/install-wispr-flow-glow /path/to/Wispr-Flow-Edge-Glow.AppImage
```

You can also set `WISPR_FLOW_APPIMAGE` before running setup to use that file.

Both **Update → Caelestia** and interactive Zsh `caelestia update` check
srivasv’s latest stable release after a successful package upgrade. A change
to the AppImage digest, picker patches, bridge, meter or bus configuration
triggers a rebuild. The picker patches use Node.js and npx to run
`@electron/asar@4.3.4`. If the picker code no longer matches or the glow
verification fails, the installed image stays in place.

The installed renderer and its libraries survive updates. A supplied AppImage must contain that renderer. The next update applies the dotfiles bridge. Restart Wispr Flow to use a new build. Run `caelestia-shell-update --rollback-wispr` to restore the previous image. The rejected combination is skipped until the vendor or local source changes.
