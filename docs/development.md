# Development & Technical Documentation

This document contains the technical architecture, internal APIs, configuration keys, backup formats, testing, and release details for **Virtual Desktop Screen Router**.

---

## Project Layout

```text
.
├── metadata.json                    # Plasma 6 KWin/Script package metadata
├── contents/
│   ├── code/
│   │   └── main.js                  # KWin JavaScript runtime script
│   ├── config/
│   │   └── main.xml                 # KConfig XT schema for System Settings UI
│   ├── ui/
│   │   └── config.ui                # Static Qt Designer form (kcm_kwin4_genericscripted)
│   └── screen-router-gui            # PySide6 (Qt6) interactive Manager GUI
├── plasmoid/
│   ├── metadata.json                # Plasma/Applet metadata (Screen Router Pager)
│   └── contents/ui/
│       └── main.qml                 # Native per-screen pager widget
├── tests/
│   ├── run.sh                       # Runs all test suites
│   ├── test_main.js                 # Mocked KWin API unit tests (Node.js)
│   ├── test_gui.py                  # GUI backend unit tests (Python unittest)
│   └── test_scripts.sh              # Shell syntax, metadata/XML, and archive checks
├── install.sh                       # CLI installer with snapshot backups & numpad binding
├── uninstall.sh                     # CLI uninstaller with versioned snapshot restore
├── package.sh                       # Builds .kwinscript and .plasmoid archives in dist/
└── .github/workflows/release.yml    # Builds, tests, and attaches dist/* to GitHub Releases
```

---

## KWin Runtime Script (`contents/code/main.js`)

### Screen Sorting & Routing
Connected outputs from `workspace.screens` are sorted left-to-right by:
1. `screen.geometry.x`
2. `screen.geometry.y`
3. `String(screen.name || "").localeCompare(...)`

Desktop number `n` (`1–9`, `index = n - 1`) resolves via:
1. Explicit assignment in `desktopScreenMap` (if that output name is currently connected).
2. Round-robin fallback: `sortedScreens[index % sortedScreens.length]`.

### Per-Screen Virtual Desktop Switching
Plasma 6.7+ exposes `workspace.setCurrentDesktopForScreen(desktop, screen)`. The script uses the following fallback chain:
1. `workspace.setCurrentDesktopForScreen(desktop, screen)` *(primary — ignores cursor/active screen)*
2. `workspace.setCurrentDesktop(desktop, screen)` *(fallback)*
3. `workspace.currentDesktop = desktop` *(last-resort fallback)*

Before switching or moving, `isPerOutputDesktopsEnabled()` checks `options.perOutputVirtualDesktops` (or `workspace.perOutputVirtualDesktops`). If KWin explicitly reports `false`, the script refuses to run and emits a forced OSD banner via `callDBus("org.kde.plasmashell", "/org/kde/osdService", "org.kde.osdService", "showText", ...)`.

### Stacklet & Native Tiling Compatibility
When moving the active window (`Ctrl+Shift+[1-9]`):
1. Checks `isMovableWindow(win)` (skips `desktopWindow`, `dock`, `notification`, `onScreenDisplay`, `specialWindow`).
2. Clears `win.tile = null` **before** calling `workspace.sendClientToScreen(win, targetScreen)` when `clearTileOnMove` is `true`.
3. Assigns `win.desktops = [targetDesktop]`.
4. Calls `workspace.sendClientToScreen(win, targetScreen)`.
5. Switches `targetScreen` to `targetDesktop` and keeps `workspace.activeWindow = win`.

### Configuration Keys (`contents/config/main.xml`)
Stored in `~/.config/kwinrc` under `[Script-kde-virtual-desktop-screen-router]` and reloaded live on `options.configChanged`:

| Key | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `desktopScreenMap` | `String` | `""` | Comma-separated `desktop=output` overrides (e.g. `1=eDP-1,2=HDMI-A-1,3=DP-1`). Empty = auto left-to-right round-robin. |
| `clearTileOnMove` | `Bool` | `true` | Clear `win.tile = null` before `workspace.sendClientToScreen()`. |
| `showOsd` | `Bool` | `false` | Show Plasma OSD feedback when switching or moving desktops. |

---

## Native Settings UI vs. Manager GUI

Like Stacklet, this project has two UIs because KWin's `kcm_kwin4_genericscripted` module (`X-KDE-ConfigModule: kwin/effects/configs/kcm_kwin4_genericscripted`) only renders static Qt Designer `.ui` forms bound to `kcfg_*` entries in `main.xml`:

- **`contents/ui/config.ui`:** Quick static settings directly inside **System Settings → KWin Scripts → Configure**.
- **`contents/screen-router-gui`:** Full PySide6 (Qt6) application (`#!/usr/bin/python3`) providing:
  - **Monitors:** Uses `kscreen-doctor -j` (with fallback to `kscreen-doctor -o` text parsing stripping ANSI escapes).
  - **Virtual Desktops:** Uses `org.kde.KWin` `/VirtualDesktopManager` D-Bus (`createDesktop`, `removeDesktop`, `setDesktopName`, `desktops` property) with fallback to `kwinrc [Desktops]`. Note: `gdbus` only annotates `uint32` on the *first* tuple in the returned array, so the parser uses `r"\((?:uint32\s+)?(\d+),\s*'([^']+)',\s*'((?:\\'|[^'])*)'\)"`.
  - **Per-Output Desktop Sync:** Reads/writes `PerOutputVirtualDesktops` in both `[Desktops]` and `[Windows]` of `kwinrc`. Unchecking it automatically sets `kde-virtual-desktop-screen-routerEnabled=false` in `[Plugins]`.
  - **Shortcuts & Conflicts:** Parses `~/.config/kglobalshortcutsrc` directly line-by-line (never Python's `configparser`, because action keys contain colons `:` and sections can be nested like `[services][org.kde.krunner.desktop]`). Handles literal `\\t` and `\t` multi-shortcut delimiters, collapses US shifted-digit aliases (`Ctrl+Shift+1` ≡ `Ctrl+!`), and splits nested groups into separate `--group` flags when calling `kwriteconfig6`.
  - **Headless CLI mode:** `./contents/screen-router-gui --check-conflicts` exits `0` when clean or `1` when conflicts are found.
  - **Restart prompts:** Explicit `QMessageBox` dialogs remind users to log out and back in when toggling `PerOutputVirtualDesktops` or saving global shortcuts.

---

## Numpad & XKB Shifted Navigation Keys

KWin's `registerShortcut()` registers a single default sequence (`Ctrl+1..9` / `Ctrl+Shift+1..9`). On full-size keyboards, holding `Shift` with a numpad digit causes XKB to switch the numpad to its navigation layer (e.g., `Shift+Numpad 5` sends `Ctrl+Shift+Num+Clear`).

`install.sh` calls `org.kde.KGlobalAccel.setShortcut` via `gdbus` to bind all three variants live for desktops `1–9`:
- Top row: `Ctrl+N` / `Ctrl+Shift+N`
- Numpad digits: `Ctrl+Num+N` / `Ctrl+Shift+Num+N`
- Numpad navigation layer: `Ctrl+Num+<NavKey>` / `Ctrl+Shift+Num+<NavKey>` (`End`, `Down`, `PageDown`, `Left`, `Clear`, `Right`, `Home`, `Up`, `PageUp`)

---

## Backup Snapshot Format

Both `install.sh` / `uninstall.sh` and `contents/screen-router-gui` share the same immutable snapshot layout:

```text
~/.local/state/kde-virtual-desktop-screen-router/backups/
├── 20261223-192648/
│   ├── manifest.json                 # id, created_at (ISO 8601), reason, desktop_count, rows
│   ├── kglobalshortcutsrc.backup     # TSV: <key>\t<raw_value> for Switch/Window to Desktop 1-9
│   ├── per_output_desktops.backup    # TSV: <Desktops_val>\t<Windows_val> (__UNSET__ if absent)
│   └── desktops.backup.json          # { "rows": 1, "desktops": [{ position, id, name }, ...] }
└── latest -> 20261223-192648
```

- Snapshots are **never overwritten or deleted** on upgrade or uninstall.
- Same-second collisions automatically append `-1`, `-2`, etc.
- Passing `--new-backup` to `./install.sh` forces a new snapshot even when upgrading an existing install.
- `./uninstall.sh` supports `--list-backups`, `--restore <snapshot-id>`, and `--no-restore`, and retains fallback support for older flat backup files directly under `~/.local/state/kde-virtual-desktop-screen-router/`.
- In the GUI, toggling `PerOutputVirtualDesktops` creates a `gui-auto-baseline` snapshot if none exist yet; unbinding conflicting shortcuts creates a `gui-shortcuts-before-unbind` snapshot first.

---

## Pager Widget (`plasmoid/`)

`io.github.kaiwalyajoshi.screenrouterpager` is a pure QML Plasma 6 Applet (`Plasma/Applet`) with zero polling and zero C++:
- Uses `org.kde.taskmanager` → `TaskManager.VirtualDesktopInfo` (`currentDesktopByScreenName`, `currentDesktopForScreenChanged`, `desktopIds`, `desktopNames`).
- Sorts `Qt.application.screens` left-to-right by `(virtualX, virtualY, name)`.
- Renders one `Rectangle` per screen with the 1-based desktop number centered inside, highlighting the box matching `Plasmoid.containment.screenGeometry`.
- Installed/upgraded via `kpackagetool6 --type=Plasma/Applet` in `install.sh`, removed in `uninstall.sh`.

---

## Testing

Run the full zero-dependency automated test suite after any major change:

```bash
./tests/run.sh
```

| Suite | Covers |
| :--- | :--- |
| `tests/test_main.js` | Shortcut registration, screen sorting/tie-breaks, 1/2/3-monitor routing, `desktopScreenMap` + fallback, `setCurrentDesktopForScreen` fallback chain, top-window focusing, `win.tile = null` ordering, `options.configChanged`, `perOutputVirtualDesktops` guard, OSD calls. |
| `tests/test_gui.py` | `kscreen-doctor -j` and `-o` ANSI parsing, `gdbus` optional `uint32` tuple parsing + `kwinrc` fallback, map parse/format, shortcut normalization, colon-containing keys & nested `[services][...]` conflict detection, nested `kwriteconfig6` flags, snapshot create/list/no-overwrite/restore. |
| `tests/test_scripts.sh` | `bash -n`, `metadata.json` / `plasmoid/metadata.json` / `main.xml` / `config.ui` validation, CLI `--help` / `--list-backups`, and clean `.kwinscript` / `.plasmoid` archive verification. |

---

## AI Agents (`AGENTS.md`)

[AGENTS.md](../AGENTS.md) at the repository root provides persistent context and guardrails for AI coding agents working on this repo:

- **Project Overview:** Summarizes the Plasma 6.7+ Wayland / KDE Store target, Stacklet compatibility, keybindings, dual UIs, snapshot backups, and packaging.
- **Documentation Rules:** Keeps `README.md` strictly end-user friendly and directs all technical updates to `docs/development.md`.
- **Testing Requirement:** Requires running `./tests/run.sh` after any major change and adding tests in `tests/test_main.js`, `tests/test_gui.py`, or `tests/test_scripts.sh` for new features or bug fixes.
- **Key Invariants:** Captures critical constraints (`setCurrentDesktopForScreen`, `win.tile = null` ordering, avoiding `configparser` on `kglobalshortcutsrc`, optional `uint32` in `gdbus` tuple parsing, immutable timestamped snapshots, and clean `dist/` archives).

Keep `AGENTS.md` in sync whenever project architecture, invariants, or workflows change.

---

## Packaging & Releases

Build both distributable archives locally:

```bash
./package.sh
```

Outputs:
- `dist/kde-virtual-desktop-screen-router-<version>.kwinscript` (contains only `metadata.json` and `contents/`, excluding `__pycache__/`, `*.pyc`, and `tests/`)
- `dist/screen-router-pager-<version>.plasmoid` (contains only `metadata.json` and `contents/`)

### Automated GitHub Releases
`.github/workflows/release.yml` runs on any pushed `v*` tag (and manual `workflow_dispatch`):
1. Verifies the tag matches `metadata.json`'s `KPlugin.Version`.
2. Runs `./tests/run.sh`.
3. Runs `./package.sh`.
4. Creates a GitHub Release with auto-generated notes and attaches `dist/*.kwinscript` and `dist/*.plasmoid`.

To cut a release:

```bash
# Bump KPlugin.Version in metadata.json (and plasmoid/metadata.json if changed)
git commit -am "Release v1.0.2"
git push origin main
git tag v1.0.2 && git push origin v1.0.2
```
