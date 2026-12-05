#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
APP="$PWD/DeskMate.app"
mkdir -p build
STAGE_ROOT=$(mktemp -d "${TMPDIR:-/tmp/}.dersodak-build.XXXXXX")
STAGED_APP="$STAGE_ROOT/DeskMate.app"
mkdir -p "$STAGED_APP/Contents/MacOS" "$STAGED_APP/Contents/Resources"
for ARCH in arm64 x86_64; do
  swiftc Sources/main.swift -O -target "$ARCH-apple-macosx12.0" -module-cache-path /tmp/dersodak-swift-cache -framework Cocoa -framework WebKit -framework UserNotifications -o "build/DersOdak-$ARCH"
done
lipo -create build/DersOdak-arm64 build/DersOdak-x86_64 -output "$STAGED_APP/Contents/MacOS/DeskMate"
cp index.html ui.css DeskMate-icon.png DeskMateStudio.icns "$STAGED_APP/Contents/Resources/"
cp -R fonts "$STAGED_APP/Contents/Resources/"
cp Info.plist "$STAGED_APP/Contents/"
xattr -dr com.apple.FinderInfo "$STAGED_APP" 2>/dev/null || true
xattr -dr com.apple.ResourceFork "$STAGED_APP" 2>/dev/null || true
xattr -d com.apple.FinderInfo "$STAGED_APP" 2>/dev/null || true
xattr -d com.apple.ResourceFork "$STAGED_APP" 2>/dev/null || true
codesign --force --sign - "$STAGED_APP"
codesign --verify --deep --strict "$STAGED_APP"
if [[ -d "$APP" ]]; then
  PREVIOUS_APP="$PWD/build/.DersOdak-previous-$(date +%Y%m%d-%H%M%S)-$$.backup"
  ditto -c -k --keepParent "$APP" "$STAGE_ROOT/DeskMate-previous.zip"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$APP" >/dev/null 2>&1 || true
  mv "$APP" "$PREVIOUS_APP"
fi
mv "$STAGED_APP" "$APP"
if [[ -n "${PREVIOUS_APP:-}" ]]; then
  mv -f "$STAGE_ROOT/DeskMate-previous.zip" "$PWD/build/DeskMate-previous.zip"
  /usr/bin/find "$PREVIOUS_APP" -depth -delete
fi
rmdir "$STAGE_ROOT"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" >/dev/null 2>&1 || true
echo "Hazır: $APP"
