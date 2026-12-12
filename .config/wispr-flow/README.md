# Wispr Flow AppImage

`bash setup.sh` installs Wispr Flow with the recording glow. It verifies the
downloads from Wispr Flow Linux and Superwhisper, then builds the AppImage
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

**Update → Caelestia** checks Wispr Flow after the package upgrade, including on days without a new shell release. It checks both the upstream digest and the local bridge, meter and bus configuration. Only a changed combination needs repacking. No separate daily timer is required.

The installed renderer and its libraries survive updates. A supplied AppImage must contain that renderer. The next update applies the dotfiles bridge. Restart Wispr Flow to use a new build. Run `caelestia-shell-update --rollback-wispr` to restore the previous image. The rejected combination is skipped until the vendor or local source changes.
