#!/usr/bin/env bash
set -euo pipefail

APP_NAME="NotchHub"
BUNDLE_ID="com.notchhub.app"
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_BUNDLE="${ROOT_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

echo "🔨 Building ${APP_NAME} (release)..."
cd "${ROOT_DIR}"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
if [[ ! -f "${BIN_PATH}" ]]; then
    echo "❌ Binary not found: ${BIN_PATH}"
    exit 1
fi

echo "📦 Packaging ${APP_NAME}.app..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"
cp "${BIN_PATH}" "${MACOS_DIR}/${APP_NAME}"

if [[ -f "${ROOT_DIR}/AppIcon.icns" ]]; then
    cp "${ROOT_DIR}/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi
if [[ -f "${ROOT_DIR}/Assets.car" ]]; then
    cp "${ROOT_DIR}/Assets.car" "${RESOURCES_DIR}/Assets.car"
fi

cat > "${CONTENTS_DIR}/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.4</string>
    <key>CFBundleVersion</key>
    <string>5</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>NotchHub controls playback in your browser, Spotify, and Apple Music.</string>
    <key>NSHumanReadableCopyright</key>
    <string>MIT License — NotchHub</string>
</dict>
</plist>
EOF

SIGN_ID="${SIGN_IDENTITY:--}"
echo "🔏 Signing ${APP_NAME}.app (${SIGN_ID})..."
codesign --force --deep --sign "${SIGN_ID}" "${APP_BUNDLE}"

echo "✅ ${APP_NAME}.app ready: ${APP_BUNDLE}"
