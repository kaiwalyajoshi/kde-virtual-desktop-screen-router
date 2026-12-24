#!/usr/bin/env bash
set -euo pipefail

SCRIPT_ID="kde-virtual-desktop-screen-router"
PLASMOID_ID="io.github.kaiwalyajoshi.screenrouterpager"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/${SCRIPT_ID}"
BACKUPS_DIR="${STATE_DIR}/backups"
LATEST_LINK="${BACKUPS_DIR}/latest"

MODE="uninstall"
TARGET_SNAP="latest"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --list-backups)
            MODE="list"
            shift
            ;;
        --restore)
            if [[ $# -lt 2 ]]; then
                echo "Error: --restore requires a backup snapshot ID." >&2
                exit 1
            fi
            TARGET_SNAP="$2"
            shift 2
            ;;
        --no-restore)
            MODE="uninstall-no-restore"
            shift
            ;;
        -h|--help)
            echo "Usage: ./uninstall.sh [--list-backups] [--restore <snapshot-id>] [--no-restore]"
            echo "  --list-backups            List available timestamped backup snapshots"
            echo "  --restore <snapshot-id>   Restore a specific backup snapshot (default: latest)"
            echo "  --no-restore              Uninstall without restoring backups"
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

list_backups() {
    if [[ ! -d "$BACKUPS_DIR" ]]; then
        echo "No timestamped backups found in $BACKUPS_DIR"
        return 0
    fi
    local latest_id=""
    if [[ -L "$LATEST_LINK" ]]; then
        latest_id="$(readlink "$LATEST_LINK")"
    fi
    local found=false
    while IFS= read -r entry; do
        local name
        name="$(basename "$entry")"
        if [[ "$name" == "latest" || ! -d "$entry" ]]; then
            continue
        fi
        found=true
        local marker=""
        [[ "$name" == "$latest_id" ]] && marker=" (latest)"
        local info=""
        if [[ -f "${entry}/manifest.json" ]] && command -v python3 >/dev/null 2>&1; then
            info="$(python3 -c "import json; m=json.load(open('${entry}/manifest.json')); print(f\"{m.get('created_at','?')}  desktops={m.get('desktop_count','?')}  rows={m.get('rows','?')}\")" 2>/dev/null || true)"
        fi
        printf '  %s%s  %s\n' "$name" "$marker" "$info"
    done < <(find "$BACKUPS_DIR" -mindepth 1 -maxdepth 1 -type d | sort -r)

    if [[ "$found" != true ]]; then
        echo "No timestamped backups found in $BACKUPS_DIR"
    fi
}

if [[ "$MODE" == "list" ]]; then
    list_backups
    exit 0
fi

resolve_snapshot_dir() {
    if [[ "$TARGET_SNAP" == "latest" ]]; then
        if [[ -d "$LATEST_LINK" ]]; then
            readlink -f "$LATEST_LINK"
            return 0
        fi
        if [[ -d "$BACKUPS_DIR" ]]; then
            local newest
            newest="$(find "$BACKUPS_DIR" -mindepth 1 -maxdepth 1 -type d | sort -r | head -n 1 || true)"
            if [[ -n "$newest" ]]; then
                echo "$newest"
                return 0
            fi
        fi
        # Legacy flat backup fallback
        if [[ -f "${STATE_DIR}/kglobalshortcutsrc.backup" || -f "${STATE_DIR}/desktops.backup.json" || -f "${STATE_DIR}/per_output_desktops.backup" ]]; then
            echo "$STATE_DIR"
            return 0
        fi
        echo ""
        return 0
    fi

    if [[ -d "${BACKUPS_DIR}/${TARGET_SNAP}" ]]; then
        echo "${BACKUPS_DIR}/${TARGET_SNAP}"
        return 0
    fi
    echo "Error: Backup snapshot '${TARGET_SNAP}' not found in ${BACKUPS_DIR}." >&2
    echo "Run './uninstall.sh --list-backups' to see available snapshots." >&2
    exit 1
}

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

remove_desktop_launcher() {
    local launcher="${XDG_DATA_HOME:-$HOME/.local/share}/applications/${SCRIPT_ID}.desktop"
    if [[ -f "$launcher" ]]; then
        rm -f "$launcher"
        echo "Removed app menu / KRunner launcher."
    fi
}

remove_script_shortcuts() {
    for n in {1..9}; do
        kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "VirtualDesktopScreenRouter: Switch to Desktop ${n}" --delete 2>/dev/null || true
        kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "VirtualDesktopScreenRouter: Window to Desktop ${n}" --delete 2>/dev/null || true
    done
    echo "Removed Virtual Desktop Screen Router shortcut entries."
}

restore_from_dir() {
    local snap_dir="$1"
    if [[ -z "$snap_dir" ]]; then
        echo "No backup snapshot found; skipping restore."
        return
    fi

    echo "Restoring from snapshot: $snap_dir"

    local sc_backup="${snap_dir}/kglobalshortcutsrc.backup"
    if [[ -f "$sc_backup" ]]; then
        while IFS=$'\t' read -r key value; do
            [[ -z "$key" ]] && continue
            if [[ -n "$value" ]]; then
                kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "$key" "$value"
            else
                kwriteconfig6 --file kglobalshortcutsrc --group kwin --key "$key" --delete 2>/dev/null || true
            fi
        done < "$sc_backup"
        echo "  Restored KWin Switch to Desktop / Window to Desktop 1-9 shortcuts."
    fi

    local po_backup="${snap_dir}/per_output_desktops.backup"
    if [[ -f "$po_backup" ]]; then
        IFS=$'\t' read -r prev_desk prev_win < "$po_backup"
        if [[ "$prev_desk" == "__UNSET__" ]]; then
            kwriteconfig6 --file kwinrc --group Desktops --key PerOutputVirtualDesktops --delete 2>/dev/null || true
        else
            kwriteconfig6 --file kwinrc --group Desktops --key PerOutputVirtualDesktops "$prev_desk"
        fi
        if [[ "$prev_win" == "__UNSET__" ]]; then
            kwriteconfig6 --file kwinrc --group Windows --key PerOutputVirtualDesktops --delete 2>/dev/null || true
        else
            kwriteconfig6 --file kwinrc --group Windows --key PerOutputVirtualDesktops "$prev_win"
        fi
        echo "  Restored PerOutputVirtualDesktops setting."
    fi

    local desks_backup="${snap_dir}/desktops.backup.json"
    if [[ -f "$desks_backup" ]]; then
        python3 - "$desks_backup" <<'PY'
import json, re, subprocess, sys
from pathlib import Path

backup_path = Path(sys.argv[1])
data = json.loads(backup_path.read_text(encoding="utf-8"))
target_desktops = data.get("desktops", [])
target_rows = int(data.get("rows", 1))
if not target_desktops:
    sys.exit(0)

def run(cmd):
    p = subprocess.run(cmd, capture_output=True, text=True, check=False)
    return p.returncode, p.stdout

def get_live():
    rc, out = run([
        "gdbus", "call", "--session",
        "-d", "org.kde.KWin",
        "-o", "/VirtualDesktopManager",
        "-m", "org.freedesktop.DBus.Properties.Get",
        "org.kde.KWin.VirtualDesktopManager",
        "desktops",
    ])
    found = []
    if rc == 0 and out.strip():
        for m in re.finditer(r"\((?:uint32\s+)?(\d+),\s*'([^']+)',\s*'((?:\\'|[^'])*)'\)", out):
            found.append({
                "position": int(m.group(1)),
                "id": m.group(2),
                "name": m.group(3).replace("\\'", "'"),
            })
        found.sort(key=lambda d: d["position"])
    return found

live = get_live()
if live:
    target_ids = {d["id"] for d in target_desktops}
    live_by_id = {d["id"]: d for d in live}

    for d in sorted(target_desktops, key=lambda x: x["position"]):
        if d["id"] not in live_by_id:
            run([
                "gdbus", "call", "--session",
                "-d", "org.kde.KWin",
                "-o", "/VirtualDesktopManager",
                "-m", "org.kde.KWin.VirtualDesktopManager.createDesktop",
                str(d["position"]), d["name"],
            ])
        elif live_by_id[d["id"]]["name"] != d["name"]:
            run([
                "gdbus", "call", "--session",
                "-d", "org.kde.KWin",
                "-o", "/VirtualDesktopManager",
                "-m", "org.kde.KWin.VirtualDesktopManager.setDesktopName",
                d["id"], d["name"],
            ])

    live_after = get_live()
    keep_count = len(live_after)
    for d in reversed(live_after):
        if keep_count <= len(target_desktops) and d["id"] in target_ids:
            continue
        if d["id"] not in target_ids and keep_count > 1:
            run([
                "gdbus", "call", "--session",
                "-d", "org.kde.KWin",
                "-o", "/VirtualDesktopManager",
                "-m", "org.kde.KWin.VirtualDesktopManager.removeDesktop",
                d["id"],
            ])
            keep_count -= 1

run(["kwriteconfig6", "--file", "kwinrc", "--group", "Desktops", "--key", "Rows", str(target_rows)])
print(f"  Restored virtual desktops ({len(target_desktops)} desktop(s), rows={target_rows}).")
PY
    fi
}

SNAP_DIR=""
if [[ "$MODE" == "uninstall" ]]; then
    SNAP_DIR="$(resolve_snapshot_dir)"
fi

remove_plasmoid() {
    if kpackagetool6 --type=Plasma/Applet --show "$PLASMOID_ID" >/dev/null 2>&1; then
        echo "Removing Plasma widget: $PLASMOID_ID"
        kpackagetool6 --type=Plasma/Applet --remove "$PLASMOID_ID"
    fi
}

remove_package
remove_plasmoid
remove_desktop_launcher
remove_script_shortcuts
if [[ "$MODE" == "uninstall" ]]; then
    restore_from_dir "$SNAP_DIR"
fi
reconfigure_kwin

echo
echo "Uninstalled '${SCRIPT_ID}'."
echo "Backup snapshots are preserved in: ${BACKUPS_DIR}"
echo "Note: If shortcut changes don't take effect immediately, log out and log back in."
