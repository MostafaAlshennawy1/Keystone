#!/usr/bin/env bash
set -euo pipefail

# Install Flutter SDK (cached under .flutter-sdk when available, otherwise shallow clone)
FLUTTER_DIR="${PWD}/.flutter-sdk"
if [ ! -x "${FLUTTER_DIR}/bin/flutter" ]; then
  echo "Cloning Flutter SDK (stable)..."
  git clone --depth 1 -b stable https://github.com/flutter/flutter.git "${FLUTTER_DIR}"
fi

export PATH="${FLUTTER_DIR}/bin:${PATH}"

flutter --version
flutter config --no-analytics --enable-web
flutter pub get

DART_DEFINES=()
if [ -n "${SUPABASE_URL:-}" ]; then
  DART_DEFINES+=("--dart-define=SUPABASE_URL=${SUPABASE_URL}")
fi
if [ -n "${SUPABASE_ANON_KEY:-}" ]; then
  DART_DEFINES+=("--dart-define=SUPABASE_ANON_KEY=${SUPABASE_ANON_KEY}")
fi

echo "Building Flutter Web (release)..."
flutter build web --release --no-source-maps --no-wasm-dry-run "${DART_DEFINES[@]}"
