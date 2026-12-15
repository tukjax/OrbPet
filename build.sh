#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
MAKE_ZIP=0

for arg in "$@"; do
  case "$arg" in
    --zip)
      MAKE_ZIP=1
      ;;
    -h|--help)
      cat <<'USAGE'
Usage: ./build.sh [--zip]

Compiles OrbPet.app for macOS. Pass --zip to also package dist/OrbPet-macos.zip.
USAGE
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

APP="$ROOT/OrbPet.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/sprites" "$APP/Contents/Resources/sounds"

/usr/bin/swiftc -O "$ROOT/Pet.swift" -o "$APP/Contents/MacOS/OrbPet" \
  -framework AppKit -framework QuartzCore -swift-version 6

cp "$ROOT/assets/sprites/"* "$APP/Contents/Resources/sprites/"
cp "$ROOT/assets/sounds/"* "$APP/Contents/Resources/sounds/"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>OrbPet</string>
<key>CFBundleIdentifier</key><string>dev.orbpet.app</string>
<key>CFBundleName</key><string>OrbPet</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST

/usr/bin/codesign --force --deep -s - "$APP"
printf '%s\n' "$APP"

if [[ "$MAKE_ZIP" -eq 1 ]]; then
  DIST="$ROOT/dist"
  STAGE="$DIST/OrbPet-macos"
  ZIP_PATH="$DIST/OrbPet-macos.zip"
  rm -rf "$STAGE" "$ZIP_PATH"
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/OrbPet.app"
  cp "$ROOT/README.md" "$STAGE/README.md"
  cp "$ROOT/LICENSE" "$STAGE/LICENSE"
  /usr/bin/ditto -c -k --sequesterRsrc "$STAGE" "$ZIP_PATH"
  printf '%s\n' "$ZIP_PATH"
fi
