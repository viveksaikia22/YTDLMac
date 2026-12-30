#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC_DIR="$ROOT/Sources"
APP_DIR="$ROOT/build/YTDLMac.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
TARGET="arm64-apple-macosx14.0"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"

swiftc \
  -target "$TARGET" \
  -sdk "$SDK_PATH" \
  -O \
  -framework AppKit \
  -framework SwiftUI \
  "$SRC_DIR/LinkDetector.swift" \
  "$SRC_DIR/OutputActions.swift" \
  "$SRC_DIR/ModelsAndDownloader.swift" \
  "$SRC_DIR/ContentView.swift" \
  "$SRC_DIR/MainNoXcode.swift" \
  -o "$MACOS_DIR/YTDLMac"

cp "$ROOT/Info.plist" "$APP_DIR/Contents/Info.plist"
codesign --force --deep --sign - "$APP_DIR"

echo "Built: $APP_DIR"
