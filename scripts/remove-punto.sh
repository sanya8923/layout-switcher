#!/bin/bash
# Удаление Punto Switcher (Яндекс). Нужен пароль администратора.
# Порядок важен: сначала выгрузить UninstallReporter (следит за папкой программы), потом удалять программу.
set -uo pipefail
TRASH="$HOME/.Trash/PuntoSwitcher-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$TRASH"
echo "1/4 выхожу из Punto Switcher"
osascript -e 'tell application id "ru.yandex.desktop.PuntoSwitcher" to quit' 2>/dev/null
sleep 2
pkill -x PuntoSwitcher 2>/dev/null
echo "2/4 выгружаю UninstallReporter (нужен пароль)"
sudo launchctl bootout "gui/$(id -u)/ru.yandex.desktop.PuntoSwitcher.UninstallReporter" 2>/dev/null
launchctl bootout "gui/$(id -u)/ru.yandex.desktop.PuntoSwitcher.UninstallReporter" 2>/dev/null
sudo mv /Library/LaunchAgents/ru.yandex.desktop.PuntoSwitcher.UninstallReporter.plist "$TRASH/" 2>/dev/null
sudo mv "/Library/Application Support/Yandex/PuntoSwitcher" "$TRASH/ApplicationSupport-PuntoSwitcher" 2>/dev/null
echo "3/4 переношу программу в Корзину"
sudo mv /Applications/PuntoSwitcher.app "$TRASH/" 2>/dev/null
echo "4/4 переношу настройки и кэш"
mv "$HOME/Library/Preferences/ru.yandex.desktop.PuntoSwitcher.plist" "$HOME/Library/Preferences/ru.yandex.punto.plist" \
   "$HOME/Library/Caches/ru.yandex.desktop.PuntoSwitcher" "$TRASH/" 2>/dev/null
sudo chown -R "$(id -un)" "$TRASH"
echo "готово: всё в $TRASH. Осталось снять Punto в «Мониторинге ввода» и «Универсальном доступе»."
launchctl print "gui/$(id -u)" 2>/dev/null | grep -i punto && echo "ВНИМАНИЕ: что-то от Punto ещё загружено" || true
