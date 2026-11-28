#!/bin/bash
# Сборка LayoutSwitcher.app в build/ и подпись своим сертификатом (scripts/make-signing-cert.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --arch arm64
APP=build/LayoutSwitcher.app
rm -f "$APP/Contents/MacOS/LayoutSwitcher" "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/LayoutSwitcher "$APP/Contents/MacOS/LayoutSwitcher"
cp Resources/Info.plist "$APP/Contents/Info.plist"

KC="$PWD/signing/layout-switcher.keychain-db"
if [ -f "$KC" ]; then
  # codesign ищет сертификат только в списке связок ключей — добавляем свою на время подписи и сразу убираем.
  ORIG=$(security list-keychains -d user | tr -d '"' | xargs)
  security unlock-keychain -p layout-switcher-local "$KC"
  security list-keychains -d user -s $ORIG "$KC"
  trap 'security list-keychains -d user -s '"$ORIG" EXIT
  codesign --force --options runtime --keychain "$KC" -s "LayoutSwitcher Local Signing" \
    -i local.layout-switcher "$APP"
else
  echo "нет своего сертификата — подпись «-»: после каждой пересборки разрешения придётся давать заново" >&2
  codesign --force --options runtime -s - -i local.layout-switcher "$APP"
fi
codesign --verify --strict "$APP"
echo "собрано: $PWD/$APP"
