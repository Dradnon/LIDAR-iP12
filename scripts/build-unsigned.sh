#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xcodebuild >/dev/null; then
  echo "Dieser Build benötigt macOS mit Xcode. Unter Windows bitte GitHub Actions verwenden."
  exit 1
fi
mkdir -p build
xcodebuild -version
xcodebuild -project LidarFenster.xcodeproj -scheme LidarFenster \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' \
  build 2>&1 | tee build/xcodebuild.log
APP_PATH='build/DerivedData/Build/Products/Release-iphoneos/LidarFenster.app'
test -f "$APP_PATH/LidarFenster"
STAGE_PATH="$(mktemp -d "${TMPDIR:-/tmp}/lidar-package.XXXXXX")"
trap 'rm -rf "$STAGE_PATH"' EXIT
mkdir -p "$STAGE_PATH/Payload"
ditto "$APP_PATH" "$STAGE_PATH/Payload/LidarFenster.app"
OUTPUT_PATH="$PWD/build/LidarFenster-unsigned.ipa"
# Remove only this generated output if rebuilding; zip otherwise retains old entries.
rm -f "$OUTPUT_PATH"
(cd "$STAGE_PATH" && /usr/bin/zip -qry "$OUTPUT_PATH" Payload)
shasum -a 256 "$OUTPUT_PATH" > build/SHA256.txt
echo "Erstellt: build/LidarFenster-unsigned.ipa (noch nicht signiert/installierbar)"
