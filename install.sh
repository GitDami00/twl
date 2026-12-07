#!/bin/zsh
# Installs TWL and hands over from BreakReminder. BreakReminder's files and data stay on disk;
# its LaunchAgent is only disabled, so ./uninstall.sh --restore-old brings it back.
set -euo pipefail

cd "$(dirname "$0")"

UID_VAL="$(id -u)"
DOMAIN="gui/${UID_VAL}"
INSTALL_DIR="$HOME/Applications"
APP_DEST="$INSTALL_DIR/TWL.app"
BINARY_PATH="$APP_DEST/Contents/MacOS/TWL"
LABEL="com.damiano.twl"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
OLD_LABEL="com.damiano.break-overlay"   # BreakReminder

echo "1/5 Building TWL.app..."
./build.sh

echo "2/5 Installing TWL.app to ${INSTALL_DIR}..."
mkdir -p "$INSTALL_DIR"
rm -rf "$APP_DEST"
cp -R "TWL.app" "$APP_DEST"
touch "$APP_DEST"

echo "3/5 Installing LaunchAgent ${LABEL}..."
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>${BINARY_PATH}</string>
        <string>--background</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key>
        <false/>
    </dict>
</dict>
</plist>
EOF

# Only one timer at a time: stop BreakReminder before TWL starts.
launchctl bootout "${DOMAIN}/${OLD_LABEL}" 2>/dev/null || true
pkill -f "BreakReminder.app/Contents/MacOS/BreakReminder" 2>/dev/null || true
launchctl bootout "${DOMAIN}/${LABEL}" 2>/dev/null || true
pkill -f "TWL.app/Contents/MacOS/TWL" 2>/dev/null || true
launchctl enable "${DOMAIN}/${LABEL}" 2>/dev/null || true
launchctl bootstrap "$DOMAIN" "$PLIST"
launchctl kickstart "${DOMAIN}/${LABEL}" 2>/dev/null || true

echo "4/5 Verifying TWL is running..."
RUNNING_PID=""
for _ in {1..10}; do
    if RUNNING_PID=$(pgrep -f "$BINARY_PATH" | head -n 1) && [[ -n "$RUNNING_PID" ]]; then
        break
    fi
    sleep 0.5
done

if [[ -z "$RUNNING_PID" ]]; then
    echo "ERROR: TWL failed to start. Re-enabling BreakReminder." >&2
    launchctl bootout "${DOMAIN}/${LABEL}" 2>/dev/null || true
    launchctl bootstrap "$DOMAIN" "$HOME/Library/LaunchAgents/${OLD_LABEL}.plist" 2>/dev/null || true
    exit 1
fi
echo "Confirmed TWL is running (PID ${RUNNING_PID})."

echo "5/5 Keeping BreakReminder disabled (${OLD_LABEL}); its app and data stay on disk."
launchctl disable "${DOMAIN}/${OLD_LABEL}" 2>/dev/null || true

echo "Installation complete."
