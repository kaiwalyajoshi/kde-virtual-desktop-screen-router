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

- **KDE Plasma 6** (with independent per-screen virtual desktops enabled, e.g. Plasma 6.6+ / 6.8).
- Up to 9 virtual desktops configured in **System Settings → Window Management → Virtual Desktops**.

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

### From KDE Store (`.kwinscript`)

1. Download the `.kwinscript` archive from the KDE Store (or install via **System Settings → Window Management → KWin Scripts → Get New...**).
2. Enable **Virtual Desktop Screen Router** in **KWin Scripts**.
3. Because KDE Store installs cannot modify your shortcut config automatically, manually unbind **Switch to Desktop 1–9** (`Ctrl+1`–`9`) and **Window to Desktop 1–9** (`Ctrl+Shift+1`–`9` / `Ctrl+!`–`(`) in **System Settings → Keyboard → Shortcuts → KWin**.

## Uninstallation

```bash
./uninstall.sh
```

What `uninstall.sh` does:
1. Disables and removes the KWin script via `kpackagetool6`.
2. Deletes the script's `VirtualDesktopScreenRouter: ...` entries from `kglobalshortcutsrc`.
3. Restores your backed-up `Switch to Desktop 1–9` and `Window to Desktop 1–9` shortcuts.
4. Reloads KWin via D-Bus.

## Stacklet / Native Tiling Compatibility

When moving a window with `Ctrl+Shift+[1-9]`, the script clears `win.tile = null` **before** calling `workspace.sendClientToScreen(win, targetScreen)`. This prevents stale tile geometry conflicts when moving windows across monitors with Plasma's native tiling or **Stacklet**.

## Packaging for the KDE Store

To build a clean `.kwinscript` archive ready to upload to [store.kde.org](https://store.kde.org/):

```bash
./package.sh
```

This outputs `dist/kde-virtual-desktop-screen-router-<version>.kwinscript` containing only `metadata.json` and `contents/`.

## License

[MIT](LICENSE)
