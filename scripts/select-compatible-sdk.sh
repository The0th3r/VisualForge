#!/bin/zsh

mkdir -p "$PROJECT_DIR/.build/ModuleCache"
export CLANG_MODULE_CACHE_PATH="$PROJECT_DIR/.build/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PROJECT_DIR/.build/ModuleCache"

function visual_forge_sdk_works() {
    print -r -- "import Foundation" \
        | swiftc -sdk "$1" -typecheck - >/dev/null 2>&1
}

if [[ -z "${SDKROOT:-}" ]]; then
    DEFAULT_SDK=$(xcrun --sdk macosx --show-sdk-path)
    SELECTED_SDK=""
    for candidate in \
        "$DEFAULT_SDK" \
        "/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk" \
        "/Library/Developer/CommandLineTools/SDKs/MacOSX12.3.sdk"
    do
        if [[ -d "$candidate" ]] && visual_forge_sdk_works "$candidate"; then
            SELECTED_SDK="$candidate"
            break
        fi
    done
    if [[ -z "$SELECTED_SDK" ]]; then
        print -u2 "No macOS SDK compatible with the installed Swift compiler was found."
        return 1
    fi
    export SDKROOT="$SELECTED_SDK"
fi
