#!/bin/bash
# Выключить автозапуск и удалить программу. Разрешения в Системных настройках снимаются руками (см. README).
set -euo pipefail
LABEL=local.layout-switcher
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
pkill -x LayoutSwitcher 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
if [ -d "$HOME/Applications/LayoutSwitcher.app" ]; then
  mv "$HOME/Applications/LayoutSwitcher.app" "$HOME/.Trash/LayoutSwitcher-$(date +%Y%m%d-%H%M%S).app"
fi
echo "автозапуск выключен, программа перенесена в Корзину"
