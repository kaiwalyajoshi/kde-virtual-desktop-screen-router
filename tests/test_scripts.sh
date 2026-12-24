#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

echo "=== shell / metadata / package tests ==="

bash -n install.sh
bash -n uninstall.sh
bash -n package.sh
echo "  PASS: bash -n on install.sh, uninstall.sh, package.sh"

/usr/bin/python3 -c '
import json, xml.etree.ElementTree as ET
meta = json.load(open("metadata.json"))
assert meta["KPackageStructure"] == "KWin/Script"
assert meta["KPlugin"]["Id"] == "kde-virtual-desktop-screen-router"
assert meta["X-KDE-ConfigModule"] == "kwin/effects/configs/kcm_kwin4_genericscripted"
ET.parse("contents/config/main.xml")
ET.parse("contents/ui/config.ui")

pmeta = json.load(open("plasmoid/metadata.json"))
assert pmeta["KPackageStructure"] == "Plasma/Applet"
assert pmeta["KPlugin"]["Id"] == "io.github.kaiwalyajoshi.screenrouterpager"
'
echo "  PASS: metadata.json, plasmoid/metadata.json, main.xml, and config.ui validated"

./install.sh --help >/dev/null
./uninstall.sh --help >/dev/null
EMPTY_STATE="$(mktemp -d)"
trap 'rm -rf "$EMPTY_STATE"' EXIT
OUT="$(XDG_STATE_HOME="$EMPTY_STATE" ./uninstall.sh --list-backups)"
echo "$OUT" | grep -q "No timestamped backups found"
echo "  PASS: install.sh/uninstall.sh CLI flags and empty backup listing"

./package.sh >/dev/null
VER="$(/usr/bin/python3 -c 'import json; print(json.load(open("metadata.json"))["KPlugin"]["Version"])')"
PKG="dist/kde-virtual-desktop-screen-router-${VER}.kwinscript"
test -f "$PKG"
CONTENTS="$(unzip -Z1 "$PKG")"
echo "$CONTENTS" | grep -qx "metadata.json"
echo "$CONTENTS" | grep -qx "contents/code/main.js"
echo "$CONTENTS" | grep -qx "contents/config/main.xml"
echo "$CONTENTS" | grep -qx "contents/ui/config.ui"
echo "$CONTENTS" | grep -qx "contents/screen-router-gui"
if echo "$CONTENTS" | grep -qE "__pycache__|\.pyc$|^tests/"; then
    echo "FAIL: unwanted files in $PKG" >&2
    exit 1
fi
echo "  PASS: package archive contents verified ($PKG)"

PVER="$(/usr/bin/python3 -c 'import json; print(json.load(open("plasmoid/metadata.json"))["KPlugin"]["Version"])')"
PPKG="dist/screen-router-pager-${PVER}.plasmoid"
test -f "$PPKG"
PCONTENTS="$(unzip -Z1 "$PPKG")"
echo "$PCONTENTS" | grep -qx "metadata.json"
echo "$PCONTENTS" | grep -qx "contents/ui/main.qml"
echo "  PASS: plasmoid archive contents verified ($PPKG)"
