#!/bin/bash
# Builds Namao.app (formerly ODM) from source.
#   ./build.sh            -> build/Namao.app
#   ./build.sh --install  -> also installs it to /Applications and opens it
#
# The .app is assembled and signed on the internal disk (in a temp folder), because
# external drives formatted as exFAT/FAT add hidden "._" files that make codesign fail.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v swift >/dev/null 2>&1; then
  echo "Swift not found. Install Apple's Command Line Tools first:"
  echo "    xcode-select --install"
  exit 1
fi

# UNIVERSAL=1 builds for both Apple Silicon and Intel (used for GitHub releases; needs Xcode).
ARCH_FLAGS=()
if [[ "${UNIVERSAL:-0}" == "1" ]]; then ARCH_FLAGS=(--arch arm64 --arch x86_64); fi

echo "==> Compiling (release)…"
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

# Build number = number of commits, so the in-app updater can compare versions.
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || true)"
COMMIT="$(git rev-parse --short HEAD 2>/dev/null || true)"

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/odm.XXXXXX")"
APP="$STAGE/Namao.app"
trap 'rm -rf "$STAGE"' EXIT

echo "==> Creating Namao.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/ODM" "$APP/Contents/MacOS/Namao"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [[ -n "$BUILD_NUMBER" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Add :ODMCommit string $COMMIT" "$APP/Contents/Info.plist" 2>/dev/null || true
  echo "    build $BUILD_NUMBER ($COMMIT)"
fi
cp -R ChromeExtension "$APP/Contents/Resources/ChromeExtension"

echo "==> Making app icon"
ICONSET="$STAGE/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Remove AppleDouble (._*) files and extended attributes copied from the external drive
find "$APP" -name '._*' -delete
xattr -cr "$APP"

echo "==> Signing (ad-hoc, for this Mac)"
codesign --force --deep --sign - "$APP"
codesign --verify --deep "$APP"

if [[ "${1:-}" == "--install" ]]; then
  echo "==> Installing to /Applications"
  pkill -x Namao 2>/dev/null || true
  pkill -x ODM 2>/dev/null || true
  # Earlier builds were called TurboDM; remove that copy so two apps don't share the browser bridge port.
  if [[ -d /Applications/TurboDM.app ]]; then
    echo "    removing the old TurboDM.app (renamed to ODM)"
    pkill -x TurboDM 2>/dev/null || true
    rm -rf /Applications/TurboDM.app
  fi
  sleep 1
  rm -rf /Applications/ODM.app /Applications/Namao.app   # the app was called ODM before
  ditto --norsrc --noextattr "$APP" /Applications/Namao.app
  open /Applications/Namao.app
  echo ""
  echo "Installed and launched: /Applications/Namao.app"
else
  rm -rf build/Namao.app
  mkdir -p build
  ditto --norsrc --noextattr "$APP" build/Namao.app
  echo ""
  echo "Done: $(pwd)/build/Namao.app"
  echo "(Run ./build.sh --install to put it in /Applications.)"
fi
