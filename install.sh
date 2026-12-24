#!/usr/bin/env bash
set -euo pipefail

SCRIPT_ID="kde-virtual-desktop-screen-router"
PLASMOID_ID="io.github.kaiwalyajoshi.screenrouterpager"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/${SCRIPT_ID}"
BACKUPS_DIR="${STATE_DIR}/backups"
LATEST_LINK="${BACKUPS_DIR}/latest"
FORCE_NEW_BACKUP=false

for arg in "$@"; do
    case "$arg" in
        --new-backup) FORCE_NEW_BACKUP=true ;;
        -h|--help)
            echo "Usage: ./install.sh [--new-backup]"
            echo "  --new-backup  Always create a fresh timestamped backup even when upgrading"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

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

is_already_installed() {
    kpackagetool6 --type=KWin/Script --show "$SCRIPT_ID" >/dev/null 2>&1
}

create_snapshot_if_needed() {
    mkdir -p "$BACKUPS_DIR"

    if is_already_installed && [[ "$FORCE_NEW_BACKUP" != true ]] && [[ -e "$LATEST_LINK" ]]; then
        echo "Upgrading existing install — preserving latest backup snapshot: $(readlink "$LATEST_LINK" || echo "$LATEST_LINK")"
        echo "  (Pass --new-backup to capture a new snapshot before upgrading.)"
        return 0
    fi

    local snap_id
    snap_id="$(date +%Y%m%d-%H%M%S)"
    local snap_dir="${BACKUPS_DIR}/${snap_id}"
    local suffix=1
    while [[ -e "$snap_dir" ]]; do
        snap_id="$(date +%Y%m%d-%H%M%S)-${suffix}"
        snap_dir="${BACKUPS_DIR}/${snap_id}"
        suffix=$((suffix + 1))
    done
    mkdir -p "$snap_dir"

    # 1. Back up conflicting KWin shortcuts
    local sc_backup="${snap_dir}/kglobalshortcutsrc.backup"
    : > "$sc_backup"
    for key in "${CONFLICTING_KEYS[@]}"; do
        value="$(kreadconfig6 --file kglobalshortcutsrc --group kwin --key "$key" --default "")"
        printf '%s\t%s\n' "$key" "$value" >> "$sc_backup"
    done

    # 2. Back up PerOutputVirtualDesktops setting
    local prev_desk prev_win
    prev_desk="$(kreadconfig6 --file kwinrc --group Desktops --key PerOutputVirtualDesktops --default "__UNSET__")"
    prev_win="$(kreadconfig6 --file kwinrc --group Windows --key PerOutputVirtualDesktops --default "__UNSET__")"
    printf '%s\t%s\n' "$prev_desk" "$prev_win" > "${snap_dir}/per_output_desktops.backup"

    # 3. Back up current virtual desktops (count, ids, names, rows)
    python3 - "${snap_dir}/desktops.backup.json" "${snap_dir}/manifest.json" "$snap_id" <<'PY'
import datetime, json, re, subprocess, sys
from pathlib import Path

desktops_path = Path(sys.argv[1])
manifest_path = Path(sys.argv[2])
snap_id = sys.argv[3]

def run(cmd):
    p = subprocess.run(cmd, capture_output=True, text=True, check=False)
    return p.returncode, p.stdout

desktops = []
rc, out = run([
    "gdbus", "call", "--session",
    "-d", "org.kde.KWin",
    "-o", "/VirtualDesktopManager",
    "-m", "org.freedesktop.DBus.Properties.Get",
    "org.kde.KWin.VirtualDesktopManager",
    "desktops",
])
if rc == 0 and out.strip():
    for m in re.finditer(r"\((?:uint32\s+)?(\d+),\s*'([^']+)',\s*'((?:\\'|[^'])*)'\)", out):
        desktops.append({
            "position": int(m.group(1)),
            "id": m.group(2),
            "name": m.group(3).replace("\\'", "'"),
        })
    desktops.sort(key=lambda d: d["position"])

if not desktops:
    rc, num_out = run(["kreadconfig6", "--file", "kwinrc", "--group", "Desktops", "--key", "Number", "--default", "1"])
    count = int(num_out.strip()) if rc == 0 and num_out.strip().isdigit() else 1
    for i in range(1, max(1, count) + 1):
        _, d_id = run(["kreadconfig6", "--file", "kwinrc", "--group", "Desktops", "--key", f"Id_{i}", "--default", f"desktop-{i}"])
        _, d_name = run(["kreadconfig6", "--file", "kwinrc", "--group", "Desktops", "--key", f"Name_{i}", "--default", f"Desktop {i}"])
        desktops.append({"position": i - 1, "id": d_id.strip(), "name": d_name.strip()})

rc, rows_out = run(["kreadconfig6", "--file", "kwinrc", "--group", "Desktops", "--key", "Rows", "--default", "1"])
rows = int(rows_out.strip()) if rc == 0 and rows_out.strip().isdigit() else 1

desktops_path.write_text(json.dumps({"rows": rows, "desktops": desktops}, indent=2), encoding="utf-8")
manifest = {
    "id": snap_id,
    "created_at": datetime.datetime.now(datetime.timezone.utc).astimezone().isoformat(timespec="seconds"),
    "reason": "install",
    "desktop_count": len(desktops),
    "rows": rows,
}
manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
PY

    # Update `latest` symlink atomically (never deleting previous snapshots)
    ln -sfn "$snap_id" "$LATEST_LINK"
    echo "Created timestamped backup snapshot: ${snap_dir}"
}

unbind_shortcuts() {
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

enable_per_output_desktops() {
    kwriteconfig6 --file kwinrc --group Desktops --key PerOutputVirtualDesktops true
    kwriteconfig6 --file kwinrc --group Windows --key PerOutputVirtualDesktops true
    echo "Enabled 'Switch desktops independently for each screen' (PerOutputVirtualDesktops=true)."
}

install_package() {
    if is_already_installed; then
        echo "Upgrading existing KWin script: $SCRIPT_ID"
        kpackagetool6 --type=KWin/Script --upgrade "$SCRIPT_DIR"
    else
        echo "Installing KWin script: $SCRIPT_ID"
        kpackagetool6 --type=KWin/Script --install "$SCRIPT_DIR"
    fi

    kwriteconfig6 --file kwinrc --group Plugins --key "${SCRIPT_ID}Enabled" true
}

install_desktop_launcher() {
    local app_dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
    local installed_gui="${XDG_DATA_HOME:-$HOME/.local/share}/kwin/scripts/${SCRIPT_ID}/contents/screen-router-gui"
    mkdir -p "$app_dir"
    if [[ -f "$installed_gui" ]]; then
        chmod +x "$installed_gui"
    fi
    cat > "${app_dir}/${SCRIPT_ID}.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Virtual Desktop Screen Router
Comment=Configure monitor routing, virtual desktops, shortcuts, and conflicts
Icon=preferences-desktop-virtual
Categories=Settings;DesktopSettings;
Exec=${installed_gui}
EOF
    echo "Added app menu / KRunner launcher: 'Virtual Desktop Screen Router'"
}

install_plasmoid() {
    local plasmoid_dir="${SCRIPT_DIR}/plasmoid"
    [[ -d "$plasmoid_dir" ]] || return 0
    if kpackagetool6 --type=Plasma/Applet --show "$PLASMOID_ID" >/dev/null 2>&1; then
        echo "Upgrading existing Plasma widget: $PLASMOID_ID"
        kpackagetool6 --type=Plasma/Applet --upgrade "$plasmoid_dir"
    else
        echo "Installing Plasma widget: $PLASMOID_ID"
        kpackagetool6 --type=Plasma/Applet --install "$plasmoid_dir"
    fi
    echo "To add it to a panel: Right-click panel -> Add or Manage Widgets -> 'Screen Router Pager'."
}

bind_numpad_shortcuts() {
    command -v gdbus >/dev/null 2>&1 || return 0
    command -v python3 >/dev/null 2>&1 || return 0
    python3 - <<'PY' >/dev/null 2>&1 || true
import subprocess
CTRL = 0x04000000
SHIFT = 0x02000000
NUM = 0x20000000
# When Shift is held with a numpad digit, XKB sends the nav keysym (End/Down/Clear/...)
NAV = {
    1: 0x01000011, # End
    2: 0x01000015, # Down
    3: 0x01000017, # PageDown
    4: 0x01000012, # Left
    5: 0x0100000b, # Clear
    6: 0x01000014, # Right
    7: 0x01000010, # Home
    8: 0x01000013, # Up
    9: 0x01000016, # PageUp
}
for n in range(1, 10):
    k = 0x30 + n
    nav = NAV[n]
    subprocess.run([
        "gdbus", "call", "--session", "-d", "org.kde.kglobalaccel", "-o", "/kglobalaccel",
        "-m", "org.kde.KGlobalAccel.setShortcut",
        f"['kwin','VirtualDesktopScreenRouter: Switch to Desktop {n}','KWin','Screen Router: Switch to Desktop {n}']",
        f"[{CTRL | k}, {CTRL | NUM | k}, {CTRL | NUM | nav}]", "6"
    ], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run([
        "gdbus", "call", "--session", "-d", "org.kde.kglobalaccel", "-o", "/kglobalaccel",
        "-m", "org.kde.KGlobalAccel.setShortcut",
        f"['kwin','VirtualDesktopScreenRouter: Window to Desktop {n}','KWin','Screen Router: Move Window to Desktop {n}']",
        f"[{CTRL | SHIFT | k}, {CTRL | SHIFT | NUM | k}, {CTRL | SHIFT | NUM | nav}]", "6"
    ], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
    echo "Bound top-row (Ctrl+1-9), numpad (Ctrl+Num+1-9), and numpad nav keys."
}

create_snapshot_if_needed
unbind_shortcuts
enable_per_output_desktops
install_package
install_plasmoid
install_desktop_launcher
reconfigure_kwin
bind_numpad_shortcuts

echo
echo "Installed and enabled '${SCRIPT_ID}'."
echo "Note: If shortcut or per-screen desktop changes don't take effect immediately, log out and log back in."
echo "To list backups: ./uninstall.sh --list-backups"
echo "To uninstall & restore latest backup: ./uninstall.sh"
