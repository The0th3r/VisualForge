#!/bin/zsh
set -euo pipefail
PROJECT_DIR=${0:A:h:h}
cd "$PROJECT_DIR"
source scripts/select-compatible-sdk.sh
tmp=$(mktemp -d /private/tmp/forge.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
swiftc -swift-version 6 -parse-as-library -sdk "$SDKROOT" -target "$(uname -m)-apple-macosx14.0" \
  Sources/VisualForge/{Models,Services}/*.swift Sources/VisualForge/App/{PromptInputModel,VisualForgeModel,CharacterTools}.swift \
  Tests/MCP/main.swift -o "$tmp/check"
"$tmp/check" "$tmp"
