#!/bin/bash
# Установка в ~/Applications и автозапуск при входе (LaunchAgent). Запускает программу.
set -euo pipefail
cd "$(dirname "$0")/.."
LABEL=local.layout-switcher
DEST="$HOME/Applications/LayoutSwitcher.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
[ -d build/LayoutSwitcher.app ] || ./scripts/build.sh

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -f "$DEST/Contents/MacOS/LayoutSwitcher" "$DEST/Contents/Info.plist"
ditto build/LayoutSwitcher.app "$DEST"

# Без StandardOutPath/StandardErrorPath: программа ничего не пишет на диск.
cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array><string>$DEST/Contents/MacOS/LayoutSwitcher</string></array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
    <key>ProcessType</key><string>Interactive</string>
    <key>LimitLoadToSessionType</key><string>Aqua</string>
</dict>
</plist>
PL
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "установлено: $DEST; автозапуск: $PLIST"
