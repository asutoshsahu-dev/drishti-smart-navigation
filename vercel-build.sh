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
DART_DEFINES=(
  "--dart-define=USE_FIREBASE=${USE_FIREBASE}"
  "--dart-define=HR_DEMO=${HR_DEMO}"
)

# Keep GROQ_API_KEY strictly server-side in api/groq/chat/completions.js so no
# secret is embedded into the public build/web/main.dart.js bundle.
if [ -n "${GROQ_API_KEY:-}" ]; then
  DART_DEFINES+=("--dart-define=GROQ_PROXY_URL=/api/groq/chat/completions")
fi
if [ -n "${GROQ_VISION_MODEL:-}" ]; then
  DART_DEFINES+=("--dart-define=GROQ_VISION_MODEL=${GROQ_VISION_MODEL}")
fi
if [ -n "${GROQ_FALLBACK_VISION_MODEL:-}" ]; then
  DART_DEFINES+=("--dart-define=GROQ_FALLBACK_VISION_MODEL=${GROQ_FALLBACK_VISION_MODEL}")
fi

flutter build web --release --no-pub "${DART_DEFINES[@]}"
