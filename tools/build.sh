#!/usr/bin/env bash
# Build bin/leatool.dex from tools/src/LeaTool.java.
# Requires JDK 11+ and the Android SDK (platform android-36, build-tools 36.0.0).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$LOCALAPPDATA/Android/Sdk}}"
PLATFORM="${PLATFORM:-android-36}"
BUILD_TOOLS="${BUILD_TOOLS:-36.0.0}"

D8="$SDK/build-tools/$BUILD_TOOLS/d8"
[ -x "$D8" ] || D8="$SDK/build-tools/$BUILD_TOOLS/d8.bat"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

javac --release 11 -nowarn \
  -cp "$SDK/platforms/$PLATFORM/android.jar" \
  -d "$WORK/classes" "$ROOT/tools/src/LeaTool.java"
"$D8" --min-api 30 --output "$WORK" "$WORK"/classes/*.class
mkdir -p "$ROOT/bin"
cp "$WORK/classes.dex" "$ROOT/bin/leatool.dex"
echo "built $ROOT/bin/leatool.dex"
