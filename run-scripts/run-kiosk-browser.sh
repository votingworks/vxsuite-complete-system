#!/bin/bash

trap '' SIGINT SIGTSTP SIGQUIT

set -euo pipefail

URL=${1:-http://localhost:3000}
: "${VX_CONFIG_ROOT:="./config"}"
: "${VX_METADATA_ROOT:="./"}"

# Prevent log spam when opening file dialogs: dconf-WARNING … "disabled:"
GSETTINGS_BACKEND=memory \
  kiosk-browser --url "${URL}" || true
