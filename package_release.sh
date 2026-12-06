#!/bin/zsh
# Builds Centipede.app and packages it for a GitHub release:
#   ~/Developer/Builds/Centipede/dist/Centipede-v<version>-macOS-arm64.dmg, .zip and SHA256SUMS-v<version>.txt
# Both downloads hold the app and its PDF user guide, built here from docs/guide/.
# Usage: ./package_release.sh 1.1
# Outside iCloud Drive (CENTIPEDE_BUILD_DIR to change it), as bundle_app.sh builds.
set -euo pipefail

cd "$(dirname "$0")"
VERSION="${1:-1.1}"
NAME="Centipede-v${VERSION}-macOS-arm64"
BUILD_DIR="${CENTIPEDE_BUILD_DIR:-$HOME/Developer/Builds/Centipede}"
DIST="$BUILD_DIR/dist"
APP="$BUILD_DIR/Centipede.app"

./bundle_app.sh

# The user guide is built, not kept in git: it goes beside the app in both downloads.
python3 docs/guide/build_guide.py
GUIDE="Centipede_UserGuide.pdf"

mkdir -p "$DIST"
rm -f "$DIST/${NAME}.zip" "$DIST/${NAME}.dmg" "$DIST/SHA256SUMS-v${VERSION}.txt"

STAGE="$(mktemp -d)"
mkdir -p "$STAGE/$NAME"
ditto --norsrc --noextattr "$APP" "$STAGE/$NAME/Centipede.app"
cp "$GUIDE" "$STAGE/$NAME/"
(cd "$STAGE" && ditto -c -k --norsrc --noextattr --keepParent "$NAME" "$DIST/${NAME}.zip")
ln -s /Applications "$STAGE/$NAME/Applications"
hdiutil create -volname "Centipede ${VERSION}" -srcfolder "$STAGE/$NAME" -ov -format UDZO -fs HFS+ "$DIST/${NAME}.dmg" >/dev/null
rm -rf "$STAGE"

(cd "$DIST" && shasum -a 256 "${NAME}.dmg" "${NAME}.zip" > "SHA256SUMS-v${VERSION}.txt")
ls -l "$DIST"
cat "$DIST/SHA256SUMS-v${VERSION}.txt"
