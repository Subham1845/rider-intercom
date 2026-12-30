#!/usr/bin/env bash
set -euo pipefail

PLATFORMS="${1:-android,ios}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="${REPO_ROOT}/app"
TMP_DIR="$(mktemp -d)"

cleanup() { rm -rf "${TMP_DIR}"; }
trap cleanup EXIT

echo "Generating fresh Flutter platform scaffolding for: ${PLATFORMS}"
flutter create \
  --org com.riderintercom \
  --project-name rider_intercom \
  --platforms="${PLATFORMS}" \
  "${TMP_DIR}/scaffold" >/dev/null

if [[ "${PLATFORMS}" == *"android"* ]] && [[ ! -d "${APP_DIR}/android" ]]; then
  cp -R "${TMP_DIR}/scaffold/android" "${APP_DIR}/android"
fi

if [[ "${PLATFORMS}" == *"ios"* ]] && [[ ! -d "${APP_DIR}/ios" ]]; then
  cp -R "${TMP_DIR}/scaffold/ios" "${APP_DIR}/ios"
fi

python3 "${REPO_ROOT}/scripts/configure_platforms.py" "${APP_DIR}"
echo "Platform setup complete."
