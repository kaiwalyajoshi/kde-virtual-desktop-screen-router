# Virtual Desktop Screen Router

**Independent, monitor-pinned virtual desktops for KDE Plasma 6.7+ (Wayland).**

By default, pressing a virtual desktop shortcut in KDE either switches *every* monitor at once or switches whichever monitor your mouse happens to be on. **Virtual Desktop Screen Router** gives each physical monitor its own dedicated set of virtual desktops — sorted **left-to-right** to match your actual desk layout — so pressing `Ctrl+[1-9]` always jumps straight to the right screen and desktop, no matter where your cursor is.

---

## What You Get (Outcomes)

- **Predictable multi-monitor workspaces:** Each monitor owns its own virtual desktops (e.g., on 3 monitors: Left → `1, 4, 7`, Center → `2, 5, 8`, Right → `3, 6, 9`), or any custom mapping you choose.
- **No more mouse-hunting:** Pressing `Ctrl+2` switches your *center* monitor to Desktop 2 even if your cursor is on your right monitor.
- **One-keystroke window moves:** Pressing `Ctrl+Shift+[1-9]` moves the active window straight to that desktop **and** its assigned monitor, switches that monitor to the desktop, and keeps focus on the window.
- **Works with both number row and numpad:** `install.sh` binds top-row digits (`Ctrl+1`–`9`), numpad digits (`Ctrl+Num+1`–`9`), and XKB shifted numpad navigation keys (`Ctrl+Shift+Num+Clear`, etc.) so shortcuts work naturally on full-size keyboards.
- **Clean Stacklet & native tiling support:** Clears `win.tile = null` before moving a window across monitors to prevent stale tile geometry conflicts.
- **Safe, reversible setup:** Captures timestamped backup snapshots of your shortcuts, virtual desktops, and `PerOutputVirtualDesktops` setting so you can restore the latest (or any previous) snapshot at any time.
- **Visual GUI manager:** Inspect your monitor arrangement, create/rename/remove virtual desktops, customize shortcuts with live conflict checking (against KWin, Stacklet, and other apps), and manage backups without touching a config file.

---

## Screenshots

| Monitors | Virtual Desktops |
| :---: | :---: |
| ![Monitors tab showing physical layout and assigned desktops](docs/screenshots/monitors.png) | ![Virtual Desktops tab for creating and assigning desktops](docs/screenshots/virtual-desktops.png) |
| **Shortcuts & Conflicts** | **Backups & Restore** |
| ![Shortcuts & Conflicts tab checking global shortcut conflicts](docs/screenshots/shortcut-conficts.png) | ![Backups & Restore tab with timestamped snapshots](docs/screenshots/backup-restore.png) |

---

## Default Monitor Mapping

Monitors are sorted left-to-right by position (`geometry.x`, breaking ties by `geometry.y`, then output name), so the mapping matches your physical desk regardless of DRM/KScreen output numbering:

```text
targetScreen = sortedScreens[(desktopNumber - 1) % sortedScreens.length]
```

| Monitor Setup | Screen 1 (Left) | Screen 2 (Center) | Screen 3 (Right) |
| :--- | :--- | :--- | :--- |
| **3 monitors** | Desktops `1, 4, 7` | Desktops `2, 5, 8` | Desktops `3, 6, 9` |
| **2 monitors** | Desktops `1, 3, 5, 7, 9` | Desktops `2, 4, 6, 8` | — |
| **1 monitor** | Desktops `1–9` | — | — |

You can override any individual desktop-to-monitor assignment in the Manager GUI or via the `desktopScreenMap` setting. If a mapped monitor is disconnected, that desktop automatically falls back to round-robin routing.

---

## Shortcuts

| Action | Top Row | Numpad |
| :--- | :--- | :--- |
| **Jump to desktop `1–9`** (on its assigned monitor) | `Ctrl+1` … `Ctrl+9` | `Ctrl+Num+1` … `Ctrl+Num+9` *(plus nav keys)* |
| **Move active window to desktop `1–9`** (and its assigned monitor) | `Ctrl+Shift+1` … `Ctrl+Shift+9` | `Ctrl+Shift+Num+1` … `Ctrl+Shift+Num+9` *(plus nav keys)* |

---

## Requirements

- **KDE Plasma 6.7+ on Wayland** (uses KWin's `workspace.setCurrentDesktopForScreen` API).
- **Switch desktops independently for each screen** (`PerOutputVirtualDesktops=true`) enabled under **System Settings → Window Management → Virtual Desktops**.
  - `./install.sh` enables this automatically and backs up your previous value.
  - The Manager GUI keeps a live synced checkbox at the top of the window and automatically disables the script if this option is turned off.
  - At runtime, if KWin reports it is disabled, the script blocks switching/moving and displays a warning popup instead of switching all monitors together.
- **Recommended:** Add the included **Screen Router Pager** widget (or KDE's built-in **Pager**) to a panel so you can see at a glance which virtual desktop each screen is currently displaying.
- **System `python3` with `PySide6`** (preinstalled on Fedora KDE and most Plasma 6 distributions) to run the optional Manager GUI.

---

## Included Pager Widget (`Screen Router Pager`)

This repo also includes a lightweight Plasma 6 panel widget (`plasmoid/`) built natively on `TaskManager.VirtualDesktopInfo` (`currentDesktopByScreenName` / `currentDesktopForScreenChanged` — zero polling, zero C++).

![Screen Router Pager showing the active virtual desktop number for each monitor](docs/screenshots/pager.png)

- Displays **one rounded box per connected monitor** sorted left-to-right (e.g., **three boxes** on a 3-monitor setup).
- Shows the **active virtual desktop number** (`1`, `2`, `3`, …) inside each box and highlights the box belonging to the screen that panel sits on.
- Hovering shows a tooltip listing every monitor's name and active desktop.
- Installed automatically by `./install.sh` (or install `dist/screen-router-pager-<version>.plasmoid` manually with `kpackagetool6 --type=Plasma/Applet -i dist/screen-router-pager-1.0.0.plasmoid`).

To add it to a panel: **Right-click panel → Add or Manage Widgets → search for `Screen Router Pager` → drag it onto your panel**.

---

## Installation

### Option 1: Install Script (Recommended)

```bash
./install.sh
```

This will:
1. Save a timestamped backup snapshot of your existing KWin desktop shortcuts, `PerOutputVirtualDesktops` setting, and virtual desktops under `~/.local/state/kde-virtual-desktop-screen-router/backups/`.
2. Unbind the conflicting built-in **Switch to Desktop 1–9** and **Window to Desktop 1–9** shortcuts (preserving their defaults in System Settings).
3. Enable **Switch desktops independently for each screen** (`PerOutputVirtualDesktops=true`).
4. Install (or upgrade) and enable the KWin script via `kpackagetool6`, and bind top-row + numpad shortcuts.
5. Add a **Virtual Desktop Screen Router** launcher to your app menu / KRunner.

> **Important:** After enabling *Switch desktops independently for each screen* for the first time (or if shortcut changes don't take effect immediately), **log out and log back in** to restart KWin.

### Option 2: KDE Store / System Settings GUI (`.kwinscript`)

KWin does not run shell scripts during GUI installs/uninstalls, so all setup features are also built directly into the Manager GUI inside the package:

1. Install via **System Settings → Window Management → KWin Scripts → Get New...** (or **Install from File...** using `dist/kde-virtual-desktop-screen-router-<version>.kwinscript`).
2. Enable **Virtual Desktop Screen Router** in **KWin Scripts**.
3. Open the bundled Manager GUI to complete setup (enables `PerOutputVirtualDesktops`, creates a timestamped baseline backup, configures desktops, and detects/unbinds shortcut conflicts):
   ```bash
   ~/.local/share/kwin/scripts/kde-virtual-desktop-screen-router/contents/screen-router-gui
   ```
4. **Log out and log back in** if `PerOutputVirtualDesktops` or global shortcuts were changed.

---

## Using the Two UIs

This script uses the same two-part layout as **Stacklet** (because KWin's built-in Settings gear icon only supports static `.ui` forms):

### 1. Interactive Manager GUI (Full Setup)
Launch **Virtual Desktop Screen Router** from your app menu / KRunner (`Alt+F2`), or run:

```bash
~/.local/share/kwin/scripts/kde-virtual-desktop-screen-router/contents/screen-router-gui
```

Tabs:
- **Monitors:** Scaled live diagram showing physical monitor arrangement, output name, resolution/refresh rate, priority, geometry, and assigned desktops.
- **Virtual Desktops:** Create, rename, or remove virtual desktops and pin each one to a specific monitor or `Auto (Left → Right)`.
- **Shortcuts & Conflicts:** Customize Jump/Move shortcuts, scan all entries in `~/.config/kglobalshortcutsrc` (including KWin, Stacklet, Plasmashell, Wacom, internal duplicates, and US shifted-digit aliases like `Ctrl+Shift+1` ≡ `Ctrl+!`), and optionally back up and unbind conflicts when applying.
- **Backups & Restore:** Create manual timestamped snapshots or restore any previous snapshot directly from the GUI.

You can also run a headless conflict check from a terminal:

```bash
./contents/screen-router-gui --check-conflicts
```

### 2. Native KWin Quick Settings
Click the **Configure** gear icon next to **Virtual Desktop Screen Router** in **System Settings → Window Management → KWin Scripts** to edit:
- **Per-desktop monitors** (`desktopScreenMap`, e.g. `1=eDP-1,2=HDMI-A-1,3=DP-1`)
- **Clear native tile before moving a window to another monitor** (`clearTileOnMove`, default `true`)
- **Show on-screen popup feedback** (`showOsd`, default `false`)

---

## Backups & Uninstallation

Snapshots are stored under:

```text
~/.local/state/kde-virtual-desktop-screen-router/backups/<YYYYMMDD-HHMMSS>/
```

Each snapshot contains `manifest.json`, `kglobalshortcutsrc.backup`, `per_output_desktops.backup`, and `desktops.backup.json`, with a `latest` symlink pointing to the newest snapshot. **Snapshots are never overwritten or deleted** on upgrade or uninstall. Pass `--new-backup` to `./install.sh` to force a fresh snapshot when upgrading.

```bash
./uninstall.sh                          # Uninstall and restore the latest backup
./uninstall.sh --list-backups           # List all saved snapshots
./uninstall.sh --restore <snapshot-id>  # Uninstall and restore a specific snapshot
./uninstall.sh --no-restore             # Uninstall without restoring backups
```

If you installed via **System Settings → KWin Scripts**, open the Manager GUI's **Backups & Restore** tab and click **Restore Selected Snapshot** *before* removing the script in System Settings.

---

## Combining with Tiling KWin Scripts (Stacklet, Krohnkite, etc.)

**Virtual Desktop Screen Router** is intentionally focused on *workspace & monitor routing* — it does not manage window layouts itself — so it pairs cleanly with KWin auto-tiling scripts to give you an i3/Hyprland/AwesomeWM-style multi-monitor workflow on KDE Plasma:

- **Screen Router** handles *which monitor shows which virtual desktop* (`Ctrl+[1-9]`) and *moving windows across screens* (`Ctrl+Shift+[1-9]`).
- **Your tiling script** handles *how windows are arranged inside each `(screen, desktop)`*.

### Compatibility Notes

| Tiler | How It Pairs | Recommended Settings |
| :--- | :--- | :--- |
| **Stacklet** *(native tiling API)* | Stacklet tiles each `(screen, virtual desktop)` independently using Plasma's native tiles. Its default shortcuts (`Meta+Alt+...`, `Meta+Shift+...`, `Meta+F`, `Meta+S`) do **not** conflict with `Ctrl+[1-9]` or `Ctrl+Shift+[1-9]`. | Keep **`clearTileOnMove`** enabled (default) so `win.tile = null` runs **before** `workspace.sendClientToScreen()` — preventing stale tile geometry across monitors and letting Stacklet re-tile the window cleanly on arrival. |
| **Krohnkite** *(geometry-based)* | Krohnkite tracks windows per screen and desktop, so moving a window with `Ctrl+Shift+[1-9]` lets it reflow naturally into the target desktop's layout. | If you bound custom Krohnkite shortcuts near `Ctrl+[1-9]` or `Ctrl+Shift+[1-9]`, run the **Shortcuts & Conflicts** tab (or `./contents/screen-router-gui --check-conflicts`) to spot and resolve overlaps. |
| **Plasma Built-in / Quick Tiling** | Works out of the box with native tile zones across monitors. | Keep **`clearTileOnMove`** enabled so windows don't carry old monitor tile bounds when moved to another screen with a different resolution or scaling. |

> **Tip:** Open **Virtual Desktop Screen Router → Shortcuts & Conflicts** anytime after installing a new KWin script — it scans **every** section of `~/.config/kglobalshortcutsrc` so you can catch conflicts immediately.

---

## Development & Publishing

Run the full automated test suite (KWin JS logic, GUI backend parsers/conflicts/snapshots, shell & package checks):

```bash
./tests/run.sh
```

Build a clean `.kwinscript` archive ready to upload to [store.kde.org](https://store.kde.org/):

```bash
./package.sh
```

The archive is written to `dist/kde-virtual-desktop-screen-router-<version>.kwinscript` and contains only `metadata.json` and `contents/` (excluding `tests/`, `__pycache__/`, and `*.pyc`).

## License

[MIT](LICENSE)
