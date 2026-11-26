#!/bin/sh
# Build "Ghostty Tray.app" and install it to ~/Applications.
set -e
cd "$(dirname "$0")"

APP="$HOME/Applications/Ghostty Tray.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O -swift-version 5 main.swift -o "$APP/Contents/MacOS/ghostty-tray" -framework AppKit

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>dev.ghostty-tray.mac</string>
  <key>CFBundleName</key><string>Ghostty Tray</string>
  <key>CFBundleDisplayName</key><string>Ghostty Tray</string>
  <key>CFBundleExecutable</key><string>ghostty-tray</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key>
  <string>Ghostty Tray controls Ghostty to open windows and toggle the quick terminal.</string>
</dict>
</plist>
PLIST

# Use Ghostty's own icon for this app (copied at build time, not stored in the repo).
if [ -f /Applications/Ghostty.app/Contents/Resources/Ghostty.icns ]; then
  mkdir -p "$APP/Contents/Resources"
  cp /Applications/Ghostty.app/Contents/Resources/Ghostty.icns "$APP/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist"
fi

codesign --force --sign - "$APP" >/dev/null 2>&1 || true

# Ghostty Quake.app: toggles the quick terminal (launcher / Dock / hotkey target).
QAPP="$HOME/Applications/Ghostty Quake.app"
rm -rf "$QAPP"
osacompile -o "$QAPP" quake.applescript
/usr/libexec/PlistBuddy -c "Add :LSUIElement bool true" "$QAPP/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :NSAppleEventsUsageDescription string \"Ghostty Quake toggles the Ghostty quick terminal.\"" "$QAPP/Contents/Info.plist" 2>/dev/null || true
if [ -f /Applications/Ghostty.app/Contents/Resources/Ghostty.icns ]; then
  cp /Applications/Ghostty.app/Contents/Resources/Ghostty.icns "$QAPP/Contents/Resources/applet.icns"
fi
codesign --force --sign - "$QAPP" >/dev/null 2>&1 || true
echo "Installed: $QAPP"

# Seed example profiles only when the profiles folder is empty.
PD="$HOME/.config/ghostty/profiles"
mkdir -p "$PD"
if [ -z "$(ls -A "$PD" 2>/dev/null)" ]; then
  cp examples/profiles/* "$PD/"
fi

echo "Installed: $APP"
