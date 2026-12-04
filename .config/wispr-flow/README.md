# Wispr Flow AppImage

Install a glow-enabled build with:

```bash
~/.local/bin/install-wispr-flow-glow /path/to/Wispr-Flow-Edge-Glow.AppImage
```

For a fresh dotfiles setup, set `WISPR_FLOW_APPIMAGE` to the same path before running `bash setup.sh`.

A user timer checks the Linux project's releases daily. It verifies the release AppImage's SHA-256 digest, carries over the bundled glow, and replaces the installed AppImage after verifying the rebuilt file. Restart Wispr Flow to use an installed update.

Run `update-wispr-flow` for a manual check. See `journalctl --user -u wispr-flow-update.service` for background update results. If a new release changes the launcher format, the updater keeps the installed version and reports the error in the journal.
