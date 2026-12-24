#!/usr/bin/env bash
set -euo pipefail

SCRIPT_ID="kde-virtual-desktop-screen-router"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/${SCRIPT_ID}"
BACKUP_FILE="${STATE_DIR}/kglobalshortcutsrc.backup"

reconfigure_kwin() {
    if command -v busctl >/dev/null 2>&1; then
        busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure >/dev/null 2>&1 || true
    elif command -v qdbus6 >/dev/null 2>&1; then
        qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
    elif command -v qdbus >/dev/null 2>&1; then
        qdbus org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
    fi
}

remove_package() {
    kwriteconfig6 --file kwinrc --group Plugins --key "${SCRIPT_ID}Enabled" --delete 2>/dev/null || true

    if kpackagetool6 --type=KWin/Script --show "$SCRIPT_ID" >/dev/null 2>&1; then
        echo "Removing KWin script: $SCRIPT_ID"
        kpackagetool6 --type=KWin/Script --remove "$SCRIPT_ID"
    else
        echo "KWin script '$SCRIPT_ID' is not currently installed."
    fi
}

remove_script_shortcuts() {
    for n in {1..9}; do
        kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "VirtualDesktopScreenRouter: Switch to Desktop ${n}" --delete 2>/dev/null || true
        kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "VirtualDesktopScreenRouter: Window to Desktop ${n}" --delete 2>/dev/null || true
    done
    echo "Removed Virtual Desktop Screen Router shortcut entries."
}

restore_shortcuts() {
    if [[ ! -f "$BACKUP_FILE" ]]; then
        echo "No shortcut backup found at $BACKUP_FILE; skipping restore."
        return
    fi

    while IFS=$'\t' read -r key value; do
        if [[ -z "$key" ]]; then
            continue
        fi
        if [[ -n "$value" ]]; then
            kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "$key" "$value"
        else
            kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "$key" --delete 2>/dev/null || true
        fi
    done < "$BACKUP_FILE"

    rm -f "$BACKUP_FILE"
    rmdir "$STATE_DIR" 2>/dev/null || true
    echo "Restored previous KWin Switch to Desktop / Window to Desktop 1-9 shortcuts."
}

remove_package
remove_script_shortcuts
restore_shortcuts
reconfigure_kwin

echo
echo "Uninstalled '${SCRIPT_ID}'."
echo "Note: If shortcut changes don't take effect immediately, log out and log back in."
