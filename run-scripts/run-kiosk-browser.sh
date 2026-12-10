#!/bin/bash

trap '' SIGINT SIGTSTP SIGQUIT

set -euo pipefail

URL=${1:-http://localhost:3000}
: "${VX_CONFIG_ROOT:="./config"}"
: "${VX_METADATA_ROOT:="./"}"

kiosk-browser --url "${URL}" || true

