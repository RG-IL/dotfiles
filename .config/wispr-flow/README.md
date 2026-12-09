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

A user timer checks the Linux project's releases daily. It verifies the release AppImage's SHA-256 digest, carries over the bundled glow, and replaces the installed AppImage after verifying the rebuilt file. Restart Wispr Flow to use an installed update.

Run `update-wispr-flow` for a manual check. See `journalctl --user -u wispr-flow-update.service` for background update results. If a new release changes the launcher format, the updater keeps the installed version and reports the error in the journal.
