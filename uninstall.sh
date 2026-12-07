#!/bin/zsh
# Removes TWL. Its data in ~/Library/Application Support/TWL is kept.
# --restore-old re-enables BreakReminder (com.damiano.break-overlay).
set -euo pipefail

UID_VAL="$(id -u)"
DOMAIN="gui/${UID_VAL}"
APP_DEST="$HOME/Applications/TWL.app"
LABEL="com.damiano.twl"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
OLD_LABEL="com.damiano.break-overlay"
OLD_PLIST="$HOME/Library/LaunchAgents/${OLD_LABEL}.plist"

echo "Stopping and unloading ${LABEL}..."
launchctl bootout "${DOMAIN}/${LABEL}" 2>/dev/null || launchctl bootout "$DOMAIN" "$PLIST" 2>/dev/null || true
pkill -f "$APP_DEST/Contents/MacOS/TWL" 2>/dev/null || true

[[ -f "$PLIST" ]] && rm -f "$PLIST" && echo "Removed ${PLIST}"
[[ -d "$APP_DEST" ]] && rm -rf "$APP_DEST" && echo "Removed ${APP_DEST}"

if [[ "${1:-}" == "--restore-old" && -f "$OLD_PLIST" ]]; then
    launchctl enable "${DOMAIN}/${OLD_LABEL}" 2>/dev/null || true
    launchctl bootstrap "$DOMAIN" "$OLD_PLIST" 2>/dev/null || true
    echo "Re-enabled BreakReminder (${OLD_LABEL})."
fi

echo "Uninstall complete. Data kept in ~/Library/Application Support/TWL."
