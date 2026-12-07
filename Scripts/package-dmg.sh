#!/usr/bin/env bash
set -euo pipefail

APP_NAME="FilterCheck"
VERSION="0.3.4"
ARCH="arm64"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
DIST_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
DMG_STAGING="${DIST_DIR}/dmg-staging"
DMG_PATH="${DIST_DIR}/${APP_NAME}-${VERSION}-macOS-${ARCH}.dmg"
ICONSET_DIR="${DIST_DIR}/AppIcon.iconset"

cd "${ROOT_DIR}"

echo "==> Running unit tests..."
swift test

echo "==> Building release binary for Apple Silicon (${ARCH})..."
swift build -c release --arch "${ARCH}"

BIN_DIR="$(swift build -c release --arch "${ARCH}" --show-bin-path)"
BIN_PATH="${BIN_DIR}/${APP_NAME}"

if [[ ! -f "${BIN_PATH}" ]]; then
    echo "Error: Compiled binary not found at ${BIN_PATH}" >&2
    exit 1
fi

echo "==> Preparing clean bundle in ${DIST_DIR}..."
rm -rf "${APP_BUNDLE}" "${DMG_STAGING}" "${ICONSET_DIR}" "${DMG_PATH}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources" "${ICONSET_DIR}"

cp "${BIN_PATH}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
strip -x "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
cp "${ROOT_DIR}/Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
cp "${ROOT_DIR}/Assets/AppIcon.png" "${APP_BUNDLE}/Contents/Resources/AppIcon.png"

echo "==> Generating Retina AppIcon.icns from Assets/AppIcon.png..."
SRC_ICON="${ROOT_DIR}/Assets/AppIcon.png"
for size in 16 32 128 256 512; do
    sips -z "${size}" "${size}" "${SRC_ICON}" --out "${ICONSET_DIR}/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "${double}" "${double}" "${SRC_ICON}" --out "${ICONSET_DIR}/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "${ICONSET_DIR}" -o "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
rm -rf "${ICONSET_DIR}"

echo "==> Applying ad-hoc Apple Silicon code signature..."
codesign --force --deep --sign - "${APP_BUNDLE}"
codesign --verify --deep --strict "${APP_BUNDLE}"

echo "==> Verifying binary architecture & bundle footprint..."
file "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
du -sh "${APP_BUNDLE}"

echo "==> Packaging drag-and-drop installer DMG..."
mkdir -p "${DMG_STAGING}"
cp -R "${APP_BUNDLE}" "${DMG_STAGING}/${APP_NAME}.app"
ln -s /Applications "${DMG_STAGING}/Applications"

hdiutil create \
    -volname "${APP_NAME} ${VERSION}" \
    -srcfolder "${DMG_STAGING}" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "${DMG_PATH}"

rm -rf "${DMG_STAGING}"

echo "==> Done! Created: ${DMG_PATH}"
ls -lh "${DMG_PATH}"
