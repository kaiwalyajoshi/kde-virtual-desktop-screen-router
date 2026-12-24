#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

node "${SCRIPT_DIR}/test_main.js"
/usr/bin/python3 "${SCRIPT_DIR}/test_gui.py"
bash "${SCRIPT_DIR}/test_scripts.sh"

echo
echo "All test suites passed."
