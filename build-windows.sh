#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
ARCH="amd64"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch)
      ARCH="${2:-}"
      shift 2
      ;;
    --arch=*)
      ARCH="${1#*=}"
      shift
      ;;
    -h|--help)
      cat <<'USAGE'
Usage: ./build-windows.sh [--arch amd64|arm64]

Cross-compiles the pure-Go Win32 OrbPet client (CGO_ENABLED=0, zero external Go deps)
and packages dist/OrbPet-windows-<arch>.zip.
USAGE
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

case "$ARCH" in
  amd64|arm64) ;;
  *)
    echo "Unsupported --arch '$ARCH'. Use amd64 or arm64." >&2
    exit 2
    ;;
esac

GO_BIN=""
if [[ -n "${GO:-}" && -x "${GO}" ]]; then
  GO_BIN="$GO"
elif [[ -x "$HOME/go/go1.24.5/bin/go" ]]; then
  GO_BIN="$HOME/go/go1.24.5/bin/go"
elif command -v go >/dev/null 2>&1; then
  GO_BIN="$(command -v go)"
else
  echo "Error: Go 1.24+ toolchain not found in PATH or \$HOME/go/go1.24.5/bin/go." >&2
  exit 1
fi

DIST="$ROOT/dist"
PKG_NAME="OrbPet-windows-${ARCH}"
STAGE="$DIST/$PKG_NAME"
ZIP_PATH="$DIST/${PKG_NAME}.zip"

rm -rf "$STAGE" "$ZIP_PATH"
mkdir -p "$STAGE/assets/sprites" "$STAGE/assets/sounds"

(
  cd "$ROOT/windows"
  GOOS=windows GOARCH="$ARCH" CGO_ENABLED=0 "$GO_BIN" build \
    -trimpath \
    -ldflags="-H=windowsgui -s -w" \
    -o "$STAGE/OrbPet.exe" \
    ./cmd/orbpet
)

cp "$ROOT/assets/sprites/"* "$STAGE/assets/sprites/"
cp "$ROOT/assets/sounds/"* "$STAGE/assets/sounds/"
cp "$ROOT/README.md" "$STAGE/README.md"
cp "$ROOT/LICENSE" "$STAGE/LICENSE"

(
  cd "$STAGE"
  zip -rq "$ZIP_PATH" OrbPet.exe assets README.md LICENSE
)

printf '%s\n' "$STAGE/OrbPet.exe"
printf '%s\n' "$ZIP_PATH"
