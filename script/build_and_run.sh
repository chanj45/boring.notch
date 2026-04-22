#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="Notch Central"
BUNDLE_ID="com.chanj45.notchcentral"
SCHEME="boringNotch"
CONFIGURATION="Debug"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/boringNotch.xcodeproj"
DERIVED_DATA_PATH="$ROOT_DIR/.build/codex-run"
APP_BUNDLE="$DERIVED_DATA_PATH/Build/Products/$CONFIGURATION/$APP_NAME.app"
APP_BINARY="$APP_BUNDLE/Contents/MacOS/$APP_NAME"
INSTALLED_APP_BUNDLE="$INSTALL_DIR/$APP_NAME.app"

build_app() {
  xcodebuild \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -derivedDataPath "$DERIVED_DATA_PATH" \
    build
}

quit_running_app() {
  /usr/bin/osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
  pkill -f "$APP_NAME.app/Contents/MacOS/$APP_NAME" >/dev/null 2>&1 || true
  pkill -f "$APP_NAME.app/Contents/XPCServices/BoringNotchXPCHelper.xpc/Contents/MacOS/BoringNotchXPCHelper" >/dev/null 2>&1 || true
  pkill -f "$APP_NAME.app/Contents/Resources/mediaremote-adapter.pl" >/dev/null 2>&1 || true
  sleep 1
}

open_app() {
  /usr/bin/open "$APP_BUNDLE"
}

open_installed_app() {
  /usr/bin/open "$INSTALLED_APP_BUNDLE"
}

install_app() {
  mkdir -p "$INSTALL_DIR"
  rm -rf "$INSTALLED_APP_BUNDLE"
  ditto "$APP_BUNDLE" "$INSTALLED_APP_BUNDLE"
}

verify_running_bundle() {
  local bundle_path="$1"
  pgrep -f "$bundle_path/Contents/MacOS/$APP_NAME" >/dev/null
}

case "$MODE" in
  run)
    quit_running_app
    build_app
    open_app
    ;;
  --debug|debug)
    quit_running_app
    build_app
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    quit_running_app
    build_app
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    quit_running_app
    build_app
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    quit_running_app
    build_app
    open_app
    sleep 1
    verify_running_bundle "$APP_BUNDLE"
    ;;
  --install|install)
    quit_running_app
    build_app
    install_app
    ;;
  --install-run|install-run)
    quit_running_app
    build_app
    install_app
    open_installed_app
    ;;
  --verify-installed|verify-installed)
    quit_running_app
    build_app
    install_app
    open_installed_app
    sleep 1
    verify_running_bundle "$INSTALLED_APP_BUNDLE"
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify|--install|--install-run|--verify-installed]" >&2
    exit 2
    ;;
esac
