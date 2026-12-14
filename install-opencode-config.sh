#!/usr/bin/env bash
# =====================================================================
#  ###  ####  #####  #### ####   ###  ##### ##### #   #  #### #### 
# #   # #   #   #   #     #   # #   # #       #   ## ## #     #   #
# #   # #   #   #   #     #   # #   # #       #   # # # #     #   #
# ##### ####    #   #     ####  ##### ####    #   #   # #     #### 
# #   # # #     #   #     # #   #   # #       #   #   # #     #    
# #   # #  #    #    #### #  #  #   # #       #   #   #  #### #    
# =====================================================================
#   Creator    : xevilmaxx
#   Avatar     : https://github.com/xevilmaxx.png
#   GitHub     : https://github.com/xevilmaxx
#   Repository : https://github.com/xevilmaxx/ArtCraftMCP
#   Purpose    : Drive your ArtCraft apps with OpenCode over MCP
# =====================================================================
#
# ============================================================
#  ArtCraftMCP - install-opencode-config.sh (Linux)
#  Merges this repo's sample_opencode.json into the current user's
#  global OpenCode config. Counterpart of install-opencode-config.bat;
#  all extra arguments are forwarded to merge-opencode-config.sh
#  (e.g. --developer-builds-only, --dev-roots DIR, --discover-only).
#
#  Source : sample_opencode.json next to this script ("." roots; its paths are
#           only the Windows default layout - discovery rediscovers each CLI)
#  Target : ${XDG_CONFIG_HOME:-~/.config}/opencode/opencode.json
#
#  MERGE behavior (does NOT overwrite):
#    - every mcp.servers entry from the repo is added/updated
#    - entries already in your global config but NOT in the repo
#      (e.g. "blender") are KEPT
#    - top-level keys already set globally (e.g. "model",
#      "small_model") are KEPT; repo only fills gaps
#    - a timestamped .bak is written before every change
#    - each CLI is located on this machine (PATH, ArtCraft Launcher
#      settings, .desktop entries, well-known roots), with progress
#      printed per app; servers whose binary is missing are omitted
#    - developer builds (cargo checkouts) are probed only when you
#      pass --developer-builds / --developer-builds-only (see README)
#
#  Unlike the .bat this script does not kill or relaunch a running
#  OpenCode: restart it yourself so it re-reads the config.
# ============================================================

set -uo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_FILE="$SRC_DIR/sample_opencode.json"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DST_DIR="$CONFIG_HOME/opencode"
DST_FILE="$DST_DIR/opencode.json"

echo "[1/4] Checking source config..."
if [ ! -f "$SRC_FILE" ]; then
  echo "ERROR: Source not found: $SRC_FILE"
  echo "Put this script next to sample_opencode.json from the ArtCraftMCP repo."
  exit 1
fi
echo "  Found: $SRC_FILE"

echo "[2/4] Ensuring target dir exists..."
if ! mkdir -p "$DST_DIR"; then
  echo "ERROR: Could not create $DST_DIR"
  exit 1
fi
echo "  Target dir: $DST_DIR"

echo "[3/4] Merging repo config into global config..."
if ! "$SRC_DIR/merge-opencode-config.sh" --repo "$SRC_FILE" --global-path "$DST_FILE" "$@"; then
  echo "ERROR: Merge failed. Your global config was NOT changed"
  echo "       (a .bak is written before any change)."
  exit 1
fi
echo "  Merged OK: $DST_FILE"

for a in "$@"; do
  if [ "$a" = "--discover-only" ]; then
    echo "(discover-only: global config untouched, skipping verification)"
    exit 0
  fi
done

echo "[4/4] Verifying OpenCode..."
if ! command -v opencode >/dev/null 2>&1; then
  echo "WARNING: 'opencode' not found on PATH."
  echo "Install OpenCode first, then re-run this script."
  echo "See README.md section \"opencode isn't installed or isn't on your PATH\"."
  exit 2
fi

echo "  Running: opencode mcp list"
opencode mcp list || true
echo
echo "Done. Missing apps are kept but disabled; re-run after installing one"
echo "to enable it. If OpenCode is already running, restart it so it"
echo "re-reads the config. See README.md, Troubleshooting, for details."
