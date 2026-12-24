#!/usr/bin/env bash
set -euo pipefail

SCRIPT_ID="kde-virtual-desktop-screen-router"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/${SCRIPT_ID}"
BACKUP_FILE="${STATE_DIR}/kglobalshortcutsrc.backup"

CONFLICTING_KEYS=()
for n in {1..9}; do
    CONFLICTING_KEYS+=("Switch to Desktop ${n}")
    CONFLICTING_KEYS+=("Window to Desktop ${n}")
done

reconfigure_kwin() {
    if command -v busctl >/dev/null 2>&1; then
        busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure >/dev/null 2>&1 || true
    elif command -v qdbus6 >/dev/null 2>&1; then
        qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
    elif command -v qdbus >/dev/null 2>&1; then
        qdbus org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
    fi
}

backup_and_unbind_shortcuts() {
    mkdir -p "$STATE_DIR"

    if [[ ! -f "$BACKUP_FILE" ]]; then
        : > "$BACKUP_FILE"
        for key in "${CONFLICTING_KEYS[@]}"; do
            value="$(kreadconfig6 --file kglobalshortcutsrc --group kwin --key "$key" --default "")"
            printf '%s\t%s\n' "$key" "$value" >> "$BACKUP_FILE"
        done
        echo "Backed up conflicting KWin shortcuts to: $BACKUP_FILE"
    else
        echo "Existing shortcut backup found at $BACKUP_FILE (keeping original backup)."
    fi

    for key in "${CONFLICTING_KEYS[@]}"; do
        value="$(kreadconfig6 --file kglobalshortcutsrc --group kwin --key "$key" --default "")"
        if [[ -z "$value" ]]; then
            continue
        fi
        # Format in kglobalshortcutsrc is: active,default,friendlyName
        default_part="$(printf '%s' "$value" | cut -d',' -f2)"
        friendly_part="$(printf '%s' "$value" | cut -d',' -f3-)"
        if [[ -n "$friendly_part" ]]; then
            kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "$key" "none,${default_part},${friendly_part}"
        else
            kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "$key" "none"
        fi
    done
    echo "Unbound built-in Switch to Desktop / Window to Desktop 1-9 shortcuts."
}

install_package() {
    if kpackagetool6 --type=KWin/Script --show "$SCRIPT_ID" >/dev/null 2>&1; then
        echo "Upgrading existing KWin script: $SCRIPT_ID"
        kpackagetool6 --type=KWin/Script --upgrade "$SCRIPT_DIR"
    else
        echo "Installing KWin script: $SCRIPT_ID"
        kpackagetool6 --type=KWin/Script --install "$SCRIPT_DIR"
    fi

    kwriteconfig6 --file kwinrc --group Plugins --key "${SCRIPT_ID}Enabled" true
}

backup_and_unbind_shortcuts
install_package
reconfigure_kwin

echo
echo "Installed and enabled '${SCRIPT_ID}'."
echo "Note: If shortcut changes don't take effect immediately, log out and log back in."
echo "To remove the script and restore your previous shortcuts, run: ./uninstall.sh"
