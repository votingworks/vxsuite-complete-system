# shellcheck shell=bash
# This file only makes sense as a `source` target, so it isn't executable.

: "${VX_CONFIG_ROOT:="/vx/config"}"
: "${VX_METADATA_ROOT:="/vx/code"}"

if [ ! -f "${VX_CONFIG_ROOT}/machine-id" ]; then
  echo "expected 'machine-id' file in ${VX_CONFIG_ROOT} but it could not be found" >&2
  exit 1
fi

if [ ! -f "${VX_CONFIG_ROOT}/machine-type" ]; then
  echo "expected 'machine-type' file in ${VX_CONFIG_ROOT} but it could not be found" >&2
  exit 1
fi

if [ ! -f "${VX_CONFIG_ROOT}/machine-manufacturer" ]; then
  echo "expected 'machine-manufacturer' file in ${VX_CONFIG_ROOT} but it could not be found" >&2
  exit 1
fi

if [ ! -f "${VX_CONFIG_ROOT}/machine-model-name" ]; then
  echo "expected 'machine-model-name' file in ${VX_CONFIG_ROOT} but it could not be found" >&2
  exit 1
fi

if [ ! -f "${VX_METADATA_ROOT}/code-version" ]; then
  echo "expected 'code-version' file in ${VX_METADATA_ROOT} but it could not be found" >&2
  exit 1
fi

if [ ! -f "${VX_METADATA_ROOT}/code-tag" ]; then
  echo "expected 'code-tag' file in ${VX_METADATA_ROOT} but it could not be found" >&2
  exit 1
fi


if [ ! -f "${VX_CONFIG_ROOT}/is-qa-image" ]; then
  echo "expected 'is-qa-image' file in ${VX_CONFIG_ROOT} but it could not be found" >&2
  exit 1
fi

VX_MACHINE_ID="$(< "${VX_CONFIG_ROOT}/machine-id")"
VX_MACHINE_TYPE="$(< "${VX_CONFIG_ROOT}/machine-type")"
VX_MACHINE_MANUFACTURER="$(< "${VX_CONFIG_ROOT}/machine-manufacturer")"
VX_MACHINE_MODEL_NAME="$(< "${VX_CONFIG_ROOT}/machine-model-name")"
VX_CODE_VERSION="$(< "${VX_METADATA_ROOT}/code-version")"
VX_CODE_TAG="$(< "${VX_METADATA_ROOT}/code-tag")"
IS_QA_IMAGE="$(< "${VX_CONFIG_ROOT}/is-qa-image")"
export VX_CONFIG_ROOT VX_MACHINE_ID VX_MACHINE_TYPE VX_MACHINE_MANUFACTURER VX_MACHINE_MODEL_NAME VX_CODE_VERSION VX_CODE_TAG IS_QA_IMAGE

if [ -f "${VX_CONFIG_ROOT}/machine-jurisdiction" ]; then
  VX_MACHINE_JURISDICTION="$(< "${VX_CONFIG_ROOT}/machine-jurisdiction")"
  export VX_MACHINE_JURISDICTION
fi

if [ -f "${VX_CONFIG_ROOT}/machine-state" ]; then
  VX_MACHINE_STATE="$(< "${VX_CONFIG_ROOT}/machine-state")"
  export VX_MACHINE_STATE
fi

if [ -f "${VX_CONFIG_ROOT}/machine-private-key-password" ]; then
  VX_MACHINE_PRIVATE_KEY_PASSWORD="$(< "${VX_CONFIG_ROOT}/machine-private-key-password")"
  export VX_MACHINE_PRIVATE_KEY_PASSWORD
fi
