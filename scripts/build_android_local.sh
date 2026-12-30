#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOKEN_SERVER_URL="${TOKEN_SERVER_URL:-}"
APP_KEY="${APP_KEY:-}"

"${REPO_ROOT}/scripts/bootstrap_platforms.sh" android

cd "${REPO_ROOT}/app"
flutter pub get
flutter build apk --release \
  --dart-define="TOKEN_SERVER_URL=${TOKEN_SERVER_URL}" \
  --dart-define="APP_KEY=${APP_KEY}"

echo ""
echo "APK ready at: app/build/app/outputs/flutter-apk/app-release.apk"
