#!/usr/bin/env bash
# Builds DeskInfo.app from the Swift package, and optionally a signed, notarised .pkg.
#
#   SIGN_ID         Developer ID Application identity. Default "-" (ad hoc, local testing only).
#   NOTARY_PROFILE  notarytool keychain profile. Set to notarise and staple.
#   INSTALLER_ID    Developer ID Installer identity. Set to build a .pkg with a LaunchAgent.
#   UNIVERSAL=1     Build arm64 + x86_64 (needs full Xcode, not just Command Line Tools).
#   OPEN=0          Do not launch the app after building (default is to quit any running copy and open the new one).
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="DeskInfo"
PLIST="Support/Info.plist"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PLIST")"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
SIGN_ID="${SIGN_ID:--}"
OUT="build"
APP="$OUT/$APP_NAME.app"

ARCH_FLAGS=()
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

echo "==> Building $APP_NAME $VERSION ($BUNDLE_ID)"
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
cp "$PLIST" "$APP/Contents/Info.plist"
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

echo "==> Signing ($SIGN_ID)"
if [[ "$SIGN_ID" == "-" ]]; then
  codesign --force --sign - "$APP"
else
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  if [[ "$SIGN_ID" == "-" ]]; then
    echo "Notarisation needs a Developer ID Application identity in SIGN_ID." >&2
    exit 1
  fi
  echo "==> Notarising app"
  ditto -c -k --keepParent "$APP" "$OUT/$APP_NAME.zip"
  xcrun notarytool submit "$OUT/$APP_NAME.zip" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
fi

if [[ -n "${INSTALLER_ID:-}" ]]; then
  echo "==> Building installer package"
  PKGROOT="$OUT/pkgroot"
  SCRIPTS="$OUT/scripts"
  PKG="$OUT/$APP_NAME-$VERSION.pkg"
  rm -rf "$PKGROOT" "$SCRIPTS"
  mkdir -p "$PKGROOT/Applications" "$PKGROOT/Library/LaunchAgents" "$SCRIPTS"

  ditto "$APP" "$PKGROOT/Applications/$APP_NAME.app"
  sed "s/__BUNDLE_ID__/$BUNDLE_ID/g" Support/LaunchAgent.plist > "$PKGROOT/Library/LaunchAgents/$BUNDLE_ID.plist"
  chmod 644 "$PKGROOT/Library/LaunchAgents/$BUNDLE_ID.plist"

  # Start the agent for whoever is logged in, so the overlay appears without a logout.
  cat > "$SCRIPTS/postinstall" <<POSTINSTALL
#!/bin/bash
AGENT="/Library/LaunchAgents/$BUNDLE_ID.plist"
CONSOLE_USER=\$(stat -f %Su /dev/console)
if [[ -n "\$CONSOLE_USER" && "\$CONSOLE_USER" != "root" && "\$CONSOLE_USER" != "loginwindow" ]]; then
  CONSOLE_UID=\$(id -u "\$CONSOLE_USER")
  launchctl bootout "gui/\$CONSOLE_UID" "\$AGENT" 2>/dev/null || true
  launchctl bootstrap "gui/\$CONSOLE_UID" "\$AGENT" || true
fi
exit 0
POSTINSTALL
  chmod 755 "$SCRIPTS/postinstall"

  # Stop Installer "relocating" the app to wherever an older copy happens to live.
  pkgbuild --analyze --root "$PKGROOT" "$OUT/component.plist"
  /usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" "$OUT/component.plist"

  pkgbuild --root "$PKGROOT" \
    --component-plist "$OUT/component.plist" \
    --scripts "$SCRIPTS" \
    --identifier "$BUNDLE_ID.pkg" \
    --version "$VERSION" \
    --install-location / \
    --sign "$INSTALLER_ID" \
    "$PKG"

  if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    echo "==> Notarising package"
    xcrun notarytool submit "$PKG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$PKG"
  fi
  echo "    $PKG"
fi

echo "==> Done: $APP"

if [[ "${OPEN:-1}" == "1" ]]; then
  # A running older copy would swallow `open` (single-instance guard), so replace it.
  pkill -x "$APP_NAME" 2>/dev/null && sleep 1 || true
  echo "==> Opening $APP"
  open "$APP"
fi
