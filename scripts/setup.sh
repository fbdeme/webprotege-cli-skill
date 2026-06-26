#!/usr/bin/env bash
# Bootstrap webprotege-cli: Node browser-control CLI (`wp`) + Python edit engine (`onto`).
#
# Usage:  bash setup.sh [TARGET_DIR]      (default: ./webprotege-cli)
# After it finishes, follow the printed `export WP_CLI=…` line.
set -euo pipefail

REPO="https://github.com/fbdeme/webprotege-cli.git"
DIR="${1:-./webprotege-cli}"

if [ ! -d "$DIR/.git" ]; then
  echo ">> cloning $REPO -> $DIR"
  git clone "$REPO" "$DIR"
else
  echo ">> reusing existing checkout at $DIR"
fi
cd "$DIR"

echo ">> Node deps + chromium"
npm install
npx playwright install chromium

echo ">> Python venv + deps"
python3 -m venv .venv
# Some minimal Python builds ship without ensurepip; bootstrap pip if the venv has none.
if ! .venv/bin/python -m pip --version >/dev/null 2>&1; then
  echo ">> venv has no pip — bootstrapping via get-pip.py"
  curl -fsSL https://bootstrap.pypa.io/get-pip.py | .venv/bin/python
fi
.venv/bin/pip install -r requirements.txt

ABS="$(pwd)"
cat <<EOF

Done. To use it:
  export WP_CLI="$ABS"
  node "\$WP_CLI/src/cli.js" --help
  "\$WP_CLI/.venv/bin/python" "\$WP_CLI/onto.py" --help

'wp' commands need a reachable WebProtégé (see the webprotege-selfhost skill).
'onto validate --reason' additionally needs Java on PATH.
EOF
