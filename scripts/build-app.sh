#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
PROJECT_DIR=${SCRIPT_DIR:h}
source "$SCRIPT_DIR/select-compatible-sdk.sh"
BUILD_ROOT="$PROJECT_DIR/build"
STAGE_ROOT=$(mktemp -d "${TMPDIR%/}/visualforge-package.XXXXXX")
trap 'rm -rf "$STAGE_ROOT"' EXIT
APP_PATH="$STAGE_ROOT/Visual Forge.app"
FINAL_APP="$BUILD_ROOT/Visual Forge.app"
FINAL_ZIP="$BUILD_ROOT/Visual Forge-macOS.zip"
CONTENTS="$APP_PATH/Contents"
RESOURCES="$CONTENTS/Resources"
MACOS="$CONTENTS/MacOS"
ICONSET="$STAGE_ROOT/VisualForge.iconset"
SOURCE_ICON="$PROJECT_DIR/Sources/VisualForge/Resources/Brand/favicon.png"

swift build --package-path "$PROJECT_DIR" -c release
BINARY_DIR=$(swift build --package-path "$PROJECT_DIR" -c release --show-bin-path)

rm -rf "$FINAL_APP"
rm -f "$FINAL_ZIP"
mkdir -p "$BUILD_ROOT" "$MACOS" "$RESOURCES" "$ICONSET"

cp "$BINARY_DIR/VisualForge" "$MACOS/VisualForge"
cp "$PROJECT_DIR/Packaging/Info.plist" "$CONTENTS/Info.plist"
cp "$SCRIPT_DIR/visualforge_mcp.py" "$RESOURCES/visualforge_mcp.py"

for spec in \
    "16 icon_16x16.png" \
    "32 icon_16x16@2x.png" \
    "32 icon_32x32.png" \
    "64 icon_32x32@2x.png" \
    "128 icon_128x128.png" \
    "256 icon_128x128@2x.png" \
    "256 icon_256x256.png" \
    "512 icon_256x256@2x.png" \
    "512 icon_512x512.png" \
    "1024 icon_512x512@2x.png"
do
    size=${spec%% *}
    name=${spec#* }
    sips -z "$size" "$size" "$SOURCE_ICON" --out "$ICONSET/$name" >/dev/null
done

iconutil -c icns "$ICONSET" -o "$RESOURCES/VisualForge.icns"

RESOURCE_BUNDLE="$BINARY_DIR/VisualForge_VisualForge.bundle"
if [[ -d "$RESOURCE_BUNDLE" ]]; then
    cp -R "$RESOURCE_BUNDLE" "$RESOURCES/"
fi

xattr -cr "$APP_PATH"
codesign --force --sign - "$APP_PATH" >/dev/null
codesign --verify --deep --strict "$APP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$STAGE_ROOT/Visual Forge-macOS.zip"

# The project may live in a File Provider-managed Documents folder. That service
# can immediately reattach FinderInfo to the convenience app copy, causing a
# strict verification race even though the staged source was verified above.
# Keep the staged bundle and its ZIP as the verified release artifacts; the
# installed copy is cleaned and verified after it leaves the managed folder.
ditto "$APP_PATH" "$FINAL_APP"
cp "$STAGE_ROOT/Visual Forge-macOS.zip" "$FINAL_ZIP"

echo "$FINAL_APP"
echo "$FINAL_ZIP"
