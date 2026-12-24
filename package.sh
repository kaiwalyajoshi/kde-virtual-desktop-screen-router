#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIST_DIR="${SCRIPT_DIR}/dist"

if command -v python3 >/dev/null 2>&1; then
    SCRIPT_ID="$(python3 -c "import json; print(json.load(open('${SCRIPT_DIR}/metadata.json'))['KPlugin']['Id'])")"
    VERSION="$(python3 -c "import json; print(json.load(open('${SCRIPT_DIR}/metadata.json'))['KPlugin']['Version'])")"
else
    SCRIPT_ID="kde-virtual-desktop-screen-router"
    VERSION="1.0.0"
fi

ARCHIVE="${DIST_DIR}/${SCRIPT_ID}-${VERSION}.kwinscript"

mkdir -p "$DIST_DIR"
rm -f "$ARCHIVE"

(
    cd "$SCRIPT_DIR"
    zip -r "$ARCHIVE" metadata.json contents/ -x "*.DS_Store" "*__pycache__*" "*.pyc"
)

echo "Created KDE Store package: $ARCHIVE"
