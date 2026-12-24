# Virtual Desktop Screen Router (KDE Plasma 6)

A KWin script for KDE Plasma 6 that routes virtual desktops `1–9` across your physical monitors sorted **left-to-right**, using independent per-screen virtual desktop switching.

Designed to work cleanly alongside Plasma's native tiling API and auto-tiling scripts like **Stacklet**.

## How It Maps Desktops

Screens are sorted left-to-right by `geometry.x` (breaking ties by `geometry.y`, then output name), so the mapping matches your physical desk layout regardless of DRM/KScreen output numbering:

```text
targetScreen = sortedScreens[(desktopNumber - 1) % sortedScreens.length]
```

| Monitor Setup | Screen 1 (Left) | Screen 2 (Center) | Screen 3 (Right) |
| :--- | :--- | :--- | :--- |
| **3 monitors** | Desktops `1, 4, 7` | Desktops `2, 5, 8` | Desktops `3, 6, 9` |
| **2 monitors** | Desktops `1, 3, 5, 7, 9` | Desktops `2, 4, 6, 8` | — |
| **1 monitor** | Desktops `1–9` | — | — |

## Keybindings

| Shortcut | Action |
| :--- | :--- |
| `Ctrl+[1-9]` | Switch the target monitor to virtual desktop `1–9` and focus its top window. |
| `Ctrl+Shift+[1-9]` | Clear any native tile (`win.tile = null`), move the active window to desktop `1–9` on its target monitor, switch that monitor to the desktop, and keep focus on the window. |

## Requirements

- **KDE Plasma 6.7+ (Wayland)** with **Switch desktops independently for each screen** (`PerOutputVirtualDesktops=true`) enabled under **System Settings → Window Management → Virtual Desktops**.
  - `./install.sh` automatically backs up and enables this setting (and `./uninstall.sh` restores it).
  - The GUI Manager displays a live synced checkbox at the top of the window; if this setting is turned off, the GUI automatically disables the KWin script so it doesn't misbehave.
  - At runtime, `main.js` also checks `options.perOutputVirtualDesktops` / `workspace.perOutputVirtualDesktops` and shows a warning OSD instead of switching all monitors together if disabled.
- Up to 9 virtual desktops configured in **System Settings → Window Management → Virtual Desktops** (you can create/remove them directly in the GUI Manager).

## Installation

### Recommended (from source — handles shortcut conflicts automatically)

```bash
./install.sh
```

What `install.sh` does:
1. Backs up your existing KWin `Switch to Desktop 1–9` and `Window to Desktop 1–9` shortcuts to `~/.local/state/kde-virtual-desktop-screen-router/kglobalshortcutsrc.backup`.
2. Unbinds those conflicting built-in shortcuts (preserving their default values in System Settings).
3. Installs (or upgrades) the KWin script via `kpackagetool6` and enables it in `kwinrc`.
4. Reloads KWin via D-Bus.

> If shortcut changes do not take effect immediately, log out and log back in.

### From KDE Store / System Settings GUI (`.kwinscript`)

KWin does not execute shell scripts during GUI install/uninstall, so everything is also built into the package itself:

1. Install via **System Settings → Window Management → KWin Scripts → Get New...** (or **Install from File...** with `dist/kde-virtual-desktop-screen-router-1.0.0.kwinscript`).
2. Enable **Virtual Desktop Screen Router** in **KWin Scripts**.
3. Launch the bundled Manager GUI to complete setup (enables `PerOutputVirtualDesktops`, takes an automatic timestamped backup snapshot, lets you arrange desktops, and detects/unbinds shortcut conflicts):
   ```bash
   ~/.local/share/kwin/scripts/kde-virtual-desktop-screen-router/contents/screen-router-gui
   ```
4. Before uninstalling via **System Settings → KWin Scripts**, open the GUI's **Backups & Restore** tab and click **Restore Selected Snapshot** to revert your shortcuts, `PerOutputVirtualDesktops` setting, and virtual desktops cleanly.

## Backups & Uninstallation

`./install.sh` creates a timestamped snapshot under `~/.local/state/kde-virtual-desktop-screen-router/backups/<YYYYMMDD-HHMMSS>/` (with a `latest` symlink) containing:
- `kglobalshortcutsrc.backup` (original `Switch to Desktop 1–9` and `Window to Desktop 1–9`)
- `per_output_desktops.backup` (original `PerOutputVirtualDesktops` setting)
- `desktops.backup.json` (original virtual desktop count, IDs, names, and rows)
- `manifest.json` (snapshot timestamp and metadata)

Snapshots are **never overwritten or deleted** on upgrade or uninstall. Pass `--new-backup` to `./install.sh` to force a new snapshot during an upgrade.

```bash
./uninstall.sh                          # Uninstall and restore the latest backup
./uninstall.sh --list-backups           # List all saved snapshots
./uninstall.sh --restore <snapshot-id>  # Uninstall and restore a specific snapshot
./uninstall.sh --no-restore             # Uninstall without restoring backups
```

## Stacklet / Native Tiling Compatibility

When moving a window with `Ctrl+Shift+[1-9]`, the script clears `win.tile = null` **before** calling `workspace.sendClientToScreen(win, targetScreen)`. This prevents stale tile geometry conflicts when moving windows across monitors with Plasma's native tiling or **Stacklet**.

## Configuration & GUI Manager

### 1. Interactive Manager GUI (recommended)
Launch **Virtual Desktop Screen Router** from your app menu / KRunner (added by `./install.sh`), or run it directly:

```bash
~/.local/share/kwin/scripts/kde-virtual-desktop-screen-router/contents/screen-router-gui
```

Requires system `python3` with `PySide6` (preinstalled on Fedora KDE / most Plasma 6 distros). Features three tabs:
1. **Monitors** — Live scaled visual layout diagram of your connected monitors, resolution/refresh rate, priority, geometry, and assigned desktops.
2. **Virtual Desktops** — Create, rename, or remove KDE virtual desktops via `VirtualDesktopManager` D-Bus, and pin each desktop to a specific monitor or `Auto (Left → Right)`.
3. **Shortcuts & Conflicts** — Edit Jump (`Ctrl+[1-9]`) and Move Window (`Ctrl+Shift+[1-9]`) shortcuts, scan all entries in `~/.config/kglobalshortcutsrc` (including KWin, Stacklet, Plasmashell, and internal duplicates; recognizes US shifted-digit aliases like `Ctrl+Shift+1` ≡ `Ctrl+!`), and optionally back up & unbind conflicts when applying.

You can also run a headless conflict check:

```bash
./contents/screen-router-gui --check-conflicts
```

### 2. Native KWin Script Settings
Click the **Configure** gear icon next to **Virtual Desktop Screen Router** in **System Settings → Window Management → KWin Scripts** to edit:
- **Per-desktop monitors** (`desktopScreenMap`, e.g. `1=eDP-1,2=HDMI-A-1,3=DP-1`)
- **Clear native tile before moving a window to another monitor** (`clearTileOnMove`, default `true`)
- **Show on-screen popup feedback** (`showOsd`, default `false`)

## Packaging for the KDE Store

To build a clean `.kwinscript` archive ready to upload to [store.kde.org](https://store.kde.org/):

```bash
./package.sh
```

This outputs `dist/kde-virtual-desktop-screen-router-<version>.kwinscript` containing only `metadata.json` and `contents/`.

## License

[MIT](LICENSE)
