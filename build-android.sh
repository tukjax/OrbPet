#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
ANDROID_DIR="$ROOT_DIR/android"
DIST_DIR="$ROOT_DIR/dist"

if [ -z "${JAVA_HOME:-}" ]; then
  if [ -d "/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home" ]; then
    export JAVA_HOME="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
  elif [ -d "$HOME/Library/Java/JavaVirtualMachines/corretto-17.jdk/Contents/Home" ]; then
    export JAVA_HOME="$HOME/Library/Java/JavaVirtualMachines/corretto-17.jdk/Contents/Home"
  elif [ -d "$HOME/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home" ]; then
    export JAVA_HOME="$HOME/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home"
  elif /usr/libexec/java_home -v 17 >/dev/null 2>&1; then
    export JAVA_HOME="$(/usr/libexec/java_home -v 17)"
  elif [ -d "$HOME/Applications/IntelliJ IDEA Ultimate.app/Contents/jbr/Contents/Home" ]; then
    export JAVA_HOME="$HOME/Applications/IntelliJ IDEA Ultimate.app/Contents/jbr/Contents/Home"
  fi
fi
if [ -z "${ANDROID_HOME:-}" ] && [ -d "$HOME/Library/Android/sdk" ]; then
  export ANDROID_HOME="$HOME/Library/Android/sdk"
fi

mkdir -p "$DIST_DIR"
cd "$ANDROID_DIR"

./gradlew --no-daemon testDebugUnitTest assembleRelease

APK_SRC="$ANDROID_DIR/app/build/outputs/apk/release/app-release.apk"
if [ ! -f "$APK_SRC" ]; then
  echo "error: release APK not found at $APK_SRC" >&2
  exit 1
fi

cp "$APK_SRC" "$DIST_DIR/OrbPet-android.apk"
echo "Built $DIST_DIR/OrbPet-android.apk"
