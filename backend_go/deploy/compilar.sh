#!/usr/bin/env bash
# Compila la web y el programa de Go. No reinicia nada.
set -euo pipefail

export PATH="$PATH:/usr/local/go/bin" HOME="${HOME:-/root}"
cd "$(dirname "$0")/.."

echo "== Web: dependencias y compilación"
npm ci --no-audit --no-fund --loglevel=error
npm run build

echo "== Go: compilación"
# Se compila aparte y se reemplaza de un golpe: si falla, queda el que estaba.
go build -o app.nuevo .
mv app.nuevo app

chown -R www-data:www-data storage
