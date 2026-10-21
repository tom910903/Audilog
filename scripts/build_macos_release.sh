#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER_DIR="$ROOT_DIR/apps/audilog_flutter"
APP_PATH="$FLUTTER_DIR/build/macos/Build/Products/Release/Audilog.app"
DIST_DIR="$ROOT_DIR/dist/macos"
ZIP_PATH="$DIST_DIR/Audilog-macos-unsigned.zip"
PKG_PATH="$DIST_DIR/Audilog-macos.pkg"
PKG_WORK_DIR="$ROOT_DIR/build/pkg"
WORKER_RESOURCE_DIR="$APP_PATH/Contents/Resources/audilog_worker"
WORKER_FILES=(
  bridge_worker.py
  app_config.py
  bridge_protocol.py
  job_queue.py
  processing_pipeline.py
  readiness.py
  path_utils.py
  whisperx_runner.py
  sherpa_diarizer.py
  speaker_merge.py
  speaker_writers.py
)

cd "$ROOT_DIR"

echo "[release-gate] Python tests"
python3 -m pytest -q

echo "[release-gate] Python compile check"
python3 -m py_compile \
  app_config.py \
  bridge_protocol.py \
  bridge_worker.py \
  job_queue.py \
  readiness.py \
  tui_app.py \
  whisper_tree.py

cd "$FLUTTER_DIR"

echo "[release-gate] Flutter analyze"
flutter analyze

echo "[release-gate] Flutter tests"
flutter test

echo "[release-gate] Dart format check"
dart format --set-exit-if-changed lib test

echo "[release-gate] Flutter macOS release build"
flutter build macos --release

if [[ ! -d "$APP_PATH" ]]; then
  echo "[release-gate] Expected app was not built: $APP_PATH" >&2
  exit 1
fi

echo "[release-gate] Bundling Python worker into $WORKER_RESOURCE_DIR"
rm -rf "$WORKER_RESOURCE_DIR"
mkdir -p "$WORKER_RESOURCE_DIR"
for worker_file in "${WORKER_FILES[@]}"; do
  cp "$ROOT_DIR/$worker_file" "$WORKER_RESOURCE_DIR/$worker_file"
done

if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
  echo "[release-gate] Code signing with CODESIGN_IDENTITY"
  codesign --deep --force --options runtime --timestamp --sign "$CODESIGN_IDENTITY" "$APP_PATH"
else
  echo "[release-gate] CODESIGN_IDENTITY not set; leaving app unsigned for local distribution"
fi

mkdir -p "$DIST_DIR"
rm -f "$ZIP_PATH"
cd "$(dirname "$APP_PATH")"

echo "[release-gate] Creating unsigned zip: $ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$(basename "$APP_PATH")" "$ZIP_PATH"

if [[ -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]]; then
  echo "[release-gate] Submitting to Apple notarization with notarytool"
  xcrun notarytool submit "$ZIP_PATH" \
    --apple-id "$APPLE_ID" \
    --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_APP_SPECIFIC_PASSWORD" \
    --wait
else
  echo "[release-gate] Apple notarization skipped; set APPLE_ID, APPLE_TEAM_ID, and APPLE_APP_SPECIFIC_PASSWORD to enable notarytool"
fi

echo "[release-gate] Building installer pkg: $PKG_PATH"
rm -rf "$PKG_WORK_DIR"
mkdir -p "$PKG_WORK_DIR/root" "$PKG_WORK_DIR/scripts"
ditto "$APP_PATH" "$PKG_WORK_DIR/root/Audilog.app"
cp "$ROOT_DIR/packaging/macos/postinstall" "$PKG_WORK_DIR/scripts/postinstall"
cp "$ROOT_DIR/requirements-whisperx-sherpa.txt" "$PKG_WORK_DIR/scripts/"
pkgbuild --analyze --root "$PKG_WORK_DIR/root" "$PKG_WORK_DIR/component.plist"
# Relocatable bundles make Installer "upgrade" a stray build copy instead of /Applications.
plutil -replace 0.BundleIsRelocatable -bool NO "$PKG_WORK_DIR/component.plist"
APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")"
rm -f "$PKG_PATH"
pkgbuild \
  --root "$PKG_WORK_DIR/root" \
  --component-plist "$PKG_WORK_DIR/component.plist" \
  --scripts "$PKG_WORK_DIR/scripts" \
  --identifier com.tom910903.audilog \
  --version "$APP_VERSION" \
  --install-location /Applications \
  "$PKG_PATH"

if [[ -n "${INSTALLER_IDENTITY:-}" ]]; then
  echo "[release-gate] Signing pkg with INSTALLER_IDENTITY"
  productsign --sign "$INSTALLER_IDENTITY" "$PKG_PATH" "$PKG_PATH.signed"
  mv "$PKG_PATH.signed" "$PKG_PATH"
else
  echo "[release-gate] INSTALLER_IDENTITY not set; pkg is unsigned"
fi

echo "[release-gate] Done: $ZIP_PATH, $PKG_PATH"
