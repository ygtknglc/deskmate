#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
PACKAGE_STAGE=$(mktemp -d /tmp/deskmate-dmg.XXXXXX)
trap 'rm -rf "$PACKAGE_STAGE"' EXIT
ditto --norsrc --noextattr DeskMate.app "$PACKAGE_STAGE/DeskMate.app"
xattr -dr com.apple.FinderInfo "$PACKAGE_STAGE/DeskMate.app" 2>/dev/null || true
xattr -dr com.apple.ResourceFork "$PACKAGE_STAGE/DeskMate.app" 2>/dev/null || true
codesign --verify --deep --strict "$PACKAGE_STAGE/DeskMate.app"
ln -s /Applications "$PACKAGE_STAGE/Applications"
cp KURULUM.txt "$PACKAGE_STAGE/Önce Oku.txt"
cp INSTALL.txt "$PACKAGE_STAGE/Read Me First.txt"
hdiutil create -volname DeskMate -srcfolder "$PACKAGE_STAGE" -format UDZO -ov "../DeskMate-macOS.dmg"
hdiutil verify "../DeskMate-macOS.dmg"
rm -f "../DeskMate-macOS.zip"
ditto -c -k --norsrc --noextattr --keepParent "$PACKAGE_STAGE/DeskMate.app" "../DeskMate-macOS.zip"
(cd .. && shasum -a 256 DeskMate-macOS.dmg DeskMate-macOS.zip > DeskMate-macOS.dmg.sha256)
