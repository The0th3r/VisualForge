#!/bin/zsh
set -euo pipefail

SCRIPT_DIR=${0:A:h}
PROJECT_DIR=${SCRIPT_DIR:h}
source "$SCRIPT_DIR/select-compatible-sdk.sh"
BUILD_ROOT="$PROJECT_DIR/.build/core-checks"
SDK_PATH="$SDKROOT"
ARCH=$(uname -m)

mkdir -p "$BUILD_ROOT/ModuleCache"

CLANG_MODULE_CACHE_PATH="$BUILD_ROOT/ModuleCache" swiftc \
    -parse-as-library \
    -sdk "$SDK_PATH" \
    -target "$ARCH-apple-macosx14.0" \
    "$PROJECT_DIR/Sources/VisualForge/Models/JSONValue.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Models/ReferenceImage.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Models/ImageMarkup.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Models/ImageModelPreset.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Models/StudioModel.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Models/Generation.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Models/ImageChat.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Models/CharacterProfile.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Models/Marinara.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Services/MarinaraClient.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Models/ProviderConfiguration.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Services/AtlasCloudClient.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Services/LocalLibraryStore.swift" \
    "$PROJECT_DIR/Sources/VisualForge/Services/ImageMarkupRenderer.swift" \
    "$PROJECT_DIR/Tests/VisualForgeCoreChecks/main.swift" \
    -o "$BUILD_ROOT/VisualForgeCoreChecks"

"$BUILD_ROOT/VisualForgeCoreChecks"
