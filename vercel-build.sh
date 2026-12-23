#!/usr/bin/env bash
set -euo pipefail

# Installs the pinned Flutter SDK on Vercel's Linux build container and builds
# the static Flutter Web HR demo into build/web.
FLUTTER_VERSION="${FLUTTER_VERSION:-3.47.1}"
FLUTTER_DIR="${FLUTTER_DIR:-/tmp/flutter}"
USE_FIREBASE="${USE_FIREBASE:-false}"
HR_DEMO="${HR_DEMO:-true}"

export FLUTTER_SUPPRESS_ANALYTICS=true
export CI=true

if [ ! -x "${FLUTTER_DIR}/bin/flutter" ]; then
  echo "Installing Flutter ${FLUTTER_VERSION}..."
  rm -rf "${FLUTTER_DIR}"
  git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git "${FLUTTER_DIR}"
fi

git config --global --add safe.directory "${FLUTTER_DIR}" || true
export PATH="${FLUTTER_DIR}/bin:${PATH}"

flutter --version
flutter config --enable-web --no-analytics
flutter pub get
flutter build web --release --no-pub \
  --dart-define="USE_FIREBASE=${USE_FIREBASE}" \
  --dart-define="HR_DEMO=${HR_DEMO}"
