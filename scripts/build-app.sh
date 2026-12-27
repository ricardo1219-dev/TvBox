#!/bin/bash
# Build TvBox.app for Apple Silicon Macs.
#
# Usage:
#   ./scripts/build-app.sh [options]
#
# Options:
#   --apk PATH          Use an existing APK instead of building from ./TvBoxOSC
#   --flavor NAME       Gradle build flavor (default: python)
#   --build-type NAME   Gradle build type: debug|release (default: debug)
#   --bundle-runtime    Bundle local Google Android CLI & droidsim runtime (~660 MB)
#                       into TvBox.app for offline portable use (do NOT redistribute
#                       Google proprietary binaries publicly).
#   --dmg               Also create a distributable dist/TvBox-<ver>-arm64.dmg disk image
#   --install           Copy built TvBox.app into /Applications/TvBox.app
#   --version VER       Bundle short version string (default: 1.0.0)
#   -h, --help          Show this help message
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="TvBox"
APP_DIR="$DIST_DIR/${APP_NAME}.app"

APK_PATH=""
FLAVOR="python"
BUILD_TYPE="debug"
BUNDLE_RUNTIME=0
MAKE_DMG=0
INSTALL_APP=0
APP_VERSION="1.0.0"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --apk) APK_PATH="$2"; shift 2 ;;
    --flavor) FLAVOR="$2"; shift 2 ;;
    --build-type) BUILD_TYPE="$2"; shift 2 ;;
    --bundle-runtime) BUNDLE_RUNTIME=1; shift ;;
    --dmg) MAKE_DMG=1; shift ;;
    --install) INSTALL_APP=1; shift ;;
    --version) APP_VERSION="$2"; shift 2 ;;
    -h|--help)
      sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

# 1. Build APK from ./TvBoxOSC if --apk was not provided
if [[ -z "$APK_PATH" ]]; then
  echo "[1/4] Building TvBoxOSC APK (${FLAVOR}/${BUILD_TYPE})..."
  CAP_FLAVOR="$(printf '%s' "$FLAVOR" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')"
  CAP_TYPE="$(printf '%s' "$BUILD_TYPE" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')"
  TASK="assemble${CAP_FLAVOR}${CAP_TYPE}"

  # Ensure local.properties exists (required by :pyramid / Chaquopy)
  if [[ ! -f "$ROOT_DIR/TvBoxOSC/local.properties" ]]; then
    SDK_DIR="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
    if [[ ! -d "$SDK_DIR" ]]; then
      echo "Error: Android SDK not found. Set ANDROID_HOME or create TvBoxOSC/local.properties." >&2
      exit 1
    fi
    printf 'sdk.dir=%s\n' "$SDK_DIR" > "$ROOT_DIR/TvBoxOSC/local.properties"
  fi

  (
    cd "$ROOT_DIR/TvBoxOSC"
    bash ./gradlew "$TASK" --console=plain
  )

  APK_PATH="$(find "$ROOT_DIR/TvBoxOSC/app/build/outputs/apk/$FLAVOR/$BUILD_TYPE" -maxdepth 1 -name '*.apk' | head -n 1)"
  if [[ -z "$APK_PATH" || ! -f "$APK_PATH" ]]; then
    echo "Error: Built APK not found under TvBoxOSC/app/build/outputs/apk/$FLAVOR/$BUILD_TYPE" >&2
    exit 1
  fi
else
  echo "[1/4] Using existing APK: $APK_PATH"
  [[ -f "$APK_PATH" ]] || { echo "Error: APK not found: $APK_PATH" >&2; exit 1; }
fi

# 2. Assemble TvBox.app bundle
echo "[2/4] Assembling $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

BUILD_NUMBER="$(date '+%Y%m%d%H%M')"
sed \
  -e "s/__APP_VERSION__/$APP_VERSION/g" \
  -e "s/__BUILD_NUMBER__/$BUILD_NUMBER/g" \
  "$ROOT_DIR/macos/Info.plist.template" > "$APP_DIR/Contents/Info.plist"

cp "$ROOT_DIR/macos/launcher.sh" "$APP_DIR/Contents/MacOS/$APP_NAME"
chmod +x "$APP_DIR/Contents/MacOS/$APP_NAME"

cp "$APK_PATH" "$APP_DIR/Contents/Resources/TvBox.apk"

# Generate AppIcon.icns from TvBoxOSC icon
ICON_PNG="$ROOT_DIR/TvBoxOSC/app/src/main/res/drawable-xxxhdpi/app_icon.png"
if [[ -f "$ICON_PNG" ]]; then
  bash "$ROOT_DIR/scripts/make-icns.sh" "$ICON_PNG" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

# 3. Optionally bundle local Google Android CLI & droidsim runtime (offline portable mode)
if [[ "$BUNDLE_RUNTIME" -eq 1 ]]; then
  echo "[3/4] Bundling local Android CLI & droidsim runtime (offline portable mode)..."
  ANDROID_BIN="${ANDROID_CLI_BIN:-$HOME/.local/bin/android}"
  [[ -x "$ANDROID_BIN" ]] || ANDROID_BIN="$(command -v android || true)"
  if [[ -z "$ANDROID_BIN" || ! -x "$ANDROID_BIN" ]]; then
    echo "Error: android CLI not found. Install it first or omit --bundle-runtime." >&2
    exit 1
  fi

  PACK_SRC=""
  for d in "$HOME/.android/cli/packs"/*/apksim; do
    if [[ -d "$d" ]]; then
      PACK_SRC="$d"
    fi
  done
  if [[ -z "$PACK_SRC" ]]; then
    echo "Error: droidsim pack not found under ~/.android/cli/packs/*/apksim." >&2
    echo "Run 'ANDROID_CLI_APKSIM=1 android apksim -- version' once to download it first." >&2
    exit 1
  fi

  PACK_VER="$(basename "$(dirname "$PACK_SRC")")"
  mkdir -p "$APP_DIR/Contents/Resources/runtime/bin" \
           "$APP_DIR/Contents/Resources/runtime/packs/$PACK_VER"
  cp "$ANDROID_BIN" "$APP_DIR/Contents/Resources/runtime/bin/android"
  chmod +x "$APP_DIR/Contents/Resources/runtime/bin/android"
  cp -a "$PACK_SRC" "$APP_DIR/Contents/Resources/runtime/packs/$PACK_VER/apksim"
  [[ -f "$HOME/.android/cli/tos_displayed" ]] && \
    cp "$HOME/.android/cli/tos_displayed" "$APP_DIR/Contents/Resources/runtime/tos_displayed"
else
  echo "[3/4] Skipping runtime bundling (lightweight Release mode: auto-guided install on first launch)."
fi

# 4. Ad-hoc codesign so macOS LaunchServices accepts the bundle cleanly
echo "[4/4] Signing $APP_DIR (ad-hoc)..."
/usr/bin/codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true

APP_SIZE="$(du -sh "$APP_DIR" | awk '{print $1}')"
echo "Done! Built $APP_DIR ($APP_SIZE)"

if [[ "$MAKE_DMG" -eq 1 ]]; then
  DMG_SUFFIX=""
  [[ "$BUNDLE_RUNTIME" -eq 1 ]] && DMG_SUFFIX="-offline"
  DMG_PATH="$DIST_DIR/${APP_NAME}-${APP_VERSION}-arm64${DMG_SUFFIX}.dmg"
  DMG_STAGE="$(mktemp -d)"
  trap 'rm -rf "$DMG_STAGE"' EXIT
  cp -a "$APP_DIR" "$DMG_STAGE/"
  ln -s /Applications "$DMG_STAGE/Applications"
  rm -f "$DMG_PATH"
  /usr/bin/hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_PATH" >/dev/null
  echo "Created DMG: $DMG_PATH ($(du -sh "$DMG_PATH" | awk '{print $1}'))"
fi

if [[ "$INSTALL_APP" -eq 1 ]]; then
  echo "Installing to /Applications/${APP_NAME}.app..."
  rm -rf "/Applications/${APP_NAME}.app"
  cp -a "$APP_DIR" "/Applications/${APP_NAME}.app"
  echo "Installed /Applications/${APP_NAME}.app"
fi
