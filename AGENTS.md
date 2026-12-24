# Agent Instructions

## Project Overview
**Virtual Desktop Screen Router** is a KDE Plasma 6.7+ (Wayland) KWin script designed to be published on the KDE Store. It uses independent per-screen virtual desktops (`PerOutputVirtualDesktops=true`) to pin virtual desktops `1–9` to specific physical monitors sorted left-to-right (e.g., on 3 monitors: Screen 1 → `1, 4, 7`, Screen 2 → `2, 5, 8`, Screen 3 → `3, 6, 9`), or according to explicit user mappings (`desktopScreenMap`).

Key capabilities:
- **Jump & Move shortcuts:** `Ctrl+[1-9]` (plus numpad equivalents) switches the assigned monitor to that virtual desktop; `Ctrl+Shift+[1-9]` moves the active window to that desktop and monitor while clearing any native tile for compatibility with auto-tilers like **Stacklet**.
- **Native KWin settings (`contents/config/main.xml`, `contents/ui/config.ui`):** quick configuration inside System Settings → KWin Scripts.
- **Interactive Manager GUI (`contents/screen-router-gui`):** PySide6 companion app for viewing monitor arrangement, creating/removing/assigning virtual desktops, customizing shortcuts with conflict checking across `~/.config/kglobalshortcutsrc`, syncing `PerOutputVirtualDesktops`, and managing timestamped backups/restores.
- **Safe install/uninstall (`install.sh`, `uninstall.sh`):** creates timestamped snapshot backups under `~/.local/state/kde-virtual-desktop-screen-router/backups/` (restoring `latest` or a chosen snapshot on uninstall), handles conflicting built-in KWin shortcuts, and enables/restores `PerOutputVirtualDesktops`.
- **Distribution (`package.sh`):** builds clean `.kwinscript` and `.plasmoid` archives under `dist/` for KDE Store / System Settings GUI installs and GitHub Releases.

## Documentation
- Keep **`README.md`** strictly end-user friendly — update it whenever user-facing features, workflows, shortcuts, screenshots, or install/uninstall steps change, without adding internal API names, config keys, or implementation details.
- Keep **`docs/development.md`** up to date with any technical changes (architecture, KWin/D-Bus APIs, config schema, parser quirks, snapshot format, testing, packaging, or release CI).

## Testing
- **Always run `./tests/run.sh` after any major change** (or any edit to `contents/code/main.js`, `contents/screen-router-gui`, `contents/config/main.xml`, `contents/ui/config.ui`, `metadata.json`, `install.sh`, `uninstall.sh`, or `package.sh`).
- If you add new functionality or fix a bug, add a corresponding test in:
  - `tests/test_main.js` — KWin JS runtime logic
  - `tests/test_gui.py` — PySide6 GUI backend helpers (parsers, conflicts, snapshots)
  - `tests/test_scripts.sh` — shell scripts, metadata/XML validation, and `.kwinscript` packaging

## Key Invariants
- Use `workspace.setCurrentDesktopForScreen(desktop, screen)` for per-screen virtual desktop switching in Plasma 6.7+ (keep `setCurrentDesktop` / `currentDesktop` as fallbacks only).
- Clear `win.tile = null` before `workspace.sendClientToScreen(win, screen)` when `clearTileOnMove` is enabled (Stacklet / native tiling compatibility).
- Do **not** use Python's `configparser` on `~/.config/kglobalshortcutsrc` — keys can contain colons (`:`) and sections can be nested (`[services][...]`).
- Keep `gdbus` tuple parsing tolerant of optional `uint32` type annotations (`(?:uint32\s+)?`).
- Never overwrite or delete existing timestamped backup snapshots under `~/.local/state/kde-virtual-desktop-screen-router/backups/`.
- Keep `dist/` archives free of `__pycache__`, `*.pyc`, and `tests/` (`./package.sh`).
