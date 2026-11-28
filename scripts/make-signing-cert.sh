#!/bin/bash
# Один раз: свой сертификат подписи в отдельной связке ключей проекта (не в связке «Вход»).
# Зачем: macOS привязывает разрешения «Универсальный доступ» и «Мониторинг ввода» к подписи.
# С постоянным сертификатом разрешения переживают пересборку; с подписью «-» их пришлось бы давать заново.
set -euo pipefail
cd "$(dirname "$0")/.."
DIR=signing
KC="$PWD/$DIR/layout-switcher.keychain-db"
PASS=layout-switcher-local
mkdir -p "$DIR"
if [ -f "$KC" ]; then echo "сертификат уже есть: $KC"; exit 0; fi
cat > "$DIR/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = LayoutSwitcher Local Signing
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$DIR/cert.cnf" \
  -keyout "$DIR/key.pem" -out "$DIR/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$DIR/key.pem" -in "$DIR/cert.pem" -out "$DIR/cert.p12" -passout pass:$PASS 2>/dev/null
security create-keychain -p "$PASS" "$KC"
security set-keychain-settings "$KC"
security unlock-keychain -p "$PASS" "$KC"
security import "$DIR/cert.p12" -k "$KC" -P "$PASS" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$PASS" "$KC" >/dev/null
rm -f "$DIR/key.pem" "$DIR/cert.p12"
echo "готово: $KC"
