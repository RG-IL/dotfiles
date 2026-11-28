# Shell setup

## Daily driver — the PR checkout

`caelestia` is a symlink to `~/Projects/caelestia-shell`, the `feat/launcher-menu`
branch of caelestia-shell (PR #2359). All the usual commands are unchanged —
`caelestia shell -d`, `-k`, `-r -d`, `toaster ...` — and now run the PR tree.
Because that tree ships its own Caelestia QML modules, `hyprland/env.lua` points
`QML2_IMPORT_PATH` and `CAELESTIA_LIB_DIR` at its `build/` directory.

- `caelestia-shell-update` — pull the branch, rebuild, restart the daily shell.
  Needs `cmake` and `ninja` (installed explicitly with pacman).
- `caelestia-shell-pr` — start the PR shell with its build paths set.

The PR checkout replaces the old custom launcher tree until the launcher changes
are merged and shipped in a regular Caelestia release. The empty
`~/.config/caelestia/menu/menu.jsonc` lets the checkout supply the menu and actions.
**Update → Caelestia** runs the standard `caelestia update`; use
`caelestia-shell-update` to update and rebuild the PR checkout itself.
