# Virtual Desktop Screen Router

**Independent, monitor-pinned virtual desktops for KDE Plasma 6.7+ (Wayland).**

By default, pressing a virtual desktop shortcut in KDE either switches *every* monitor at once or switches whichever monitor your mouse happens to be on. **Virtual Desktop Screen Router** gives each physical monitor its own dedicated set of virtual desktops — matched **left-to-right** to your desk layout — so pressing `Ctrl+[1-9]` always jumps straight to the right screen and desktop, no matter where your cursor is.

---

## What You Get

- **Dedicated workspaces per monitor:** Each screen owns its own virtual desktops (e.g., on 3 monitors: Left → `1, 4, 7`, Center → `2, 5, 8`, Right → `3, 6, 9`), or any custom layout you pick.
- **Cursor-independent switching:** Pressing `Ctrl+2` switches your *center* monitor to Desktop 2 even if your mouse is on your right monitor.
- **One-keystroke window moves:** Pressing `Ctrl+Shift+[1-9]` moves the active window straight to that desktop **and** its assigned monitor, switches that monitor to the desktop, and keeps focus on the window.
- **Number row and numpad support:** Works with both the top number row and the keyboard numpad.
- **Plays nicely with tiling scripts:** Designed to work smoothly alongside **Stacklet**, **Krohnkite**, and Plasma's built-in tiling.
- **Easy visual Manager app:** View your monitor layout, add/rename/remove virtual desktops, customize shortcuts with conflict warnings, and manage backups without editing any config files.
- **Included Pager widget:** Shows one box per monitor in your panel with each screen's current virtual desktop number.
- **Safe and reversible:** Automatically saves timestamped backups of your previous settings so you can restore them anytime.

---

## Screenshots

| Monitors | Virtual Desktops |
| :---: | :---: |
| ![Monitors tab showing physical layout and assigned desktops](docs/screenshots/monitors.png) | ![Virtual Desktops tab for creating and assigning desktops](docs/screenshots/virtual-desktops.png) |
| **Shortcuts & Conflicts** | **Backups & Restore** |
| ![Shortcuts & Conflicts tab checking global shortcut conflicts](docs/screenshots/shortcut-conficts.png) | ![Backups & Restore tab with timestamped snapshots](docs/screenshots/backup-restore.png) |

---

## Included Pager Widget

**Screen Router Pager** is a compact panel widget that shows one box per connected monitor (left-to-right), with the active virtual desktop number inside each box. The box for the monitor that panel sits on is highlighted, and hovering shows each screen's name and current desktop.

![Screen Router Pager showing the active virtual desktop number for each monitor](docs/screenshots/pager.png)

To add it to a panel: **Right-click your panel → Add or Manage Widgets → search for `Screen Router Pager` → drag it onto your panel.**

---

## Default Monitor Mapping

Monitors are ordered left-to-right to match your physical desk:

| Monitor Setup | Screen 1 (Left) | Screen 2 (Center) | Screen 3 (Right) |
| :--- | :--- | :--- | :--- |
| **3 monitors** | Desktops `1, 4, 7` | Desktops `2, 5, 8` | Desktops `3, 6, 9` |
| **2 monitors** | Desktops `1, 3, 5, 7, 9` | Desktops `2, 4, 6, 8` | — |
| **1 monitor** | Desktops `1–9` | — | — |

You can customize any desktop's assigned monitor in the Manager app. If a monitor is disconnected, its desktops automatically fall back to your remaining screens.

---

## Shortcuts

| Action | Top Row | Numpad |
| :--- | :--- | :--- |
| **Jump to desktop `1–9`** | `Ctrl+1` … `Ctrl+9` | `Ctrl+Num+1` … `Ctrl+Num+9` |
| **Move active window to desktop `1–9`** | `Ctrl+Shift+1` … `Ctrl+Shift+9` | `Ctrl+Shift+Num+1` … `Ctrl+Shift+Num+9` |

---

## Requirements

- **KDE Plasma 6.7 or newer** on **Wayland**.
- **Switch desktops independently for each screen** enabled in **System Settings → Window Management → Virtual Desktops** (the installer and Manager app can turn this on for you).
- **System `python3` with `PySide6`** (already included on Fedora KDE and most Plasma 6 distributions) for the Manager app.

---

## Installation

### Option 1: Install Script (Recommended)

```bash
./install.sh
```

The installer backs up your current desktop settings and shortcuts, clears conflicting built-in desktop shortcuts, enables independent per-screen desktops, installs the KWin script and **Screen Router Pager** widget, and adds **Virtual Desktop Screen Router** to your app menu.

> **Important:** After enabling *Switch desktops independently for each screen* for the first time (or if new shortcuts don't respond right away), **log out and log back in** to restart KWin.

### Option 2: System Settings / KDE Store

1. Download the `.kwinscript` file from the **Releases** page (or the KDE Store).
2. Open **System Settings → Window Management → KWin Scripts**, click **Install from File…**, and select the `.kwinscript` file.
3. Enable **Virtual Desktop Screen Router** in the list.
4. Open the Manager app to finish setup (enabling independent per-screen desktops, saving a backup, arranging desktops, and checking for shortcut conflicts):
   ```bash
   ~/.local/share/kwin/scripts/kde-virtual-desktop-screen-router/contents/screen-router-gui
   ```
5. **Log out and log back in** if prompted.

---

## Using the Manager App

Open **Virtual Desktop Screen Router** from your app menu or KRunner (`Alt+F2`). It has four tabs:

- **Monitors:** Visual layout of your connected monitors and which desktops are assigned to each.
- **Virtual Desktops:** Add, rename, or remove desktops and pick which monitor each desktop belongs to.
- **Shortcuts & Conflicts:** Customize your jump/move shortcuts, see warnings if any shortcut clashes with KWin or another app (like Stacklet or Krohnkite), and optionally back up and clear conflicts when applying.
- **Backups & Restore:** Create a snapshot anytime or restore an earlier snapshot with one click.

*(You can also access quick settings from the gear icon next to **Virtual Desktop Screen Router** in **System Settings → Window Management → KWin Scripts**.)*

---

## Works With Tiling Scripts

This script handles *which screen and virtual desktop* a window belongs to, while your tiling script handles *how windows are arranged* inside that desktop:

- **Stacklet:** Works cleanly together out of the box — moving a window across monitors clears its previous tile so Stacklet can re-tile it cleanly on the new screen, and default shortcuts don't overlap.
- **Krohnkite:** Moved windows reflow into the target desktop's layout. Use the **Shortcuts & Conflicts** tab if you've customized Krohnkite shortcuts.
- **Built-in Plasma Tiling:** Keeps cross-monitor moves clean even when your monitors have different resolutions or scaling.

---

## Backups & Uninstalling

Your previous shortcuts, virtual desktops, and per-screen desktop setting are saved in timestamped backups that are never overwritten or deleted.

```bash
./uninstall.sh                          # Uninstall and restore the latest backup
./uninstall.sh --list-backups           # See all saved backups
./uninstall.sh --restore <snapshot-id>  # Uninstall and restore a specific backup
./uninstall.sh --no-restore             # Uninstall without restoring backups
```

If you installed through **System Settings → KWin Scripts**, open the Manager app's **Backups & Restore** tab and restore your snapshot *before* removing the script in System Settings.

---

## Historical Background

This project exists thanks to one of the longest-awaited features in KDE history: **"Switch desktops independently for each screen"** (per-screen / per-output virtual desktops), which landed in **KDE Plasma 6.7** on Wayland after **nearly 21 years**.

- **[KDE Bug #107302](https://bugs.kde.org/show_bug.cgi?id=107302)** — originally filed in June 2005 (during the KDE 3.3 era) and blocked for two decades by X11/EWMH limitations that forced every monitor to switch virtual desktops together.
- Implemented for Wayland and merged for **Plasma 6.7**, finally letting each monitor display and switch its own virtual desktop independently.
- **Further reading:**
  - **[XDA Developers — Fedora KDE finally lets my monitors use different virtual desktops](https://www.xda-developers.com/fedora-kde-finally-lets-my-monitors-use-different-virtual-desktops-and-it-makes-my-second-screen-more-useful/)**
  - **[KDE Blogs — *This Week in Plasma* (April 18, 2026): *"Per-Screen Virtual Desktops and Wayland Session Restore"*](https://blogs.kde.org/2026/04/18/this-week-in-plasma-per-screen-virtual-desktops-and-wayland-session-restore/)**
  - **[Phoronix — KDE Plasma 6.7 resolves the 21-year-old multi-monitor virtual desktop request](https://www.phoronix.com/news/KDE-Per-Screen-Virt-Desktops)**
  - **[It's FOSS — Per-screen virtual desktops in KDE Plasma](https://itsfoss.com/news/kde-plasma-per-screen-virtual-desktops/)** & **[TechPowerUp — Optional per-display virtual desktop support](https://www.techpowerup.com/348269/kde-update-adds-optional-per-display-virtual-desktop-support)**

**Virtual Desktop Screen Router** builds on top of that single checkbox — pinning specific virtual desktops to specific physical monitors so your keyboard shortcuts always know which screen to switch.

---

## Inspiration & Related Projects

This project is inspired by and designed to complement these fantastic window managers and KWin scripts:

- **[i3wm](https://i3wm.org/)** — the classic tiling window manager that popularized keyboard-driven workspaces pinned to specific monitors.
- **[AeroSpace](https://github.com/nikitabobko/AeroSpace#related-projects)** — i3-like tiling window manager for macOS with fast, predictable multi-monitor workspaces.
- **[Krohnkite](https://github.com/esjeon/krohnkite)** — a dynamic tiling script for KWin that brings automatic window layouts to KDE Plasma.
- **[Stacklet](https://github.com/aic0d3r/stacklet)** — an auto-tiling KWin script built on Plasma's native tiling API, whose dual settings/helper design also inspired this project's Manager app.

---

## Technical Details & Contributing

For architecture notes, configuration keys, testing (`./tests/run.sh`), packaging (`./package.sh`), and release automation, see [docs/development.md](docs/development.md).

## License

[MIT](LICENSE)
