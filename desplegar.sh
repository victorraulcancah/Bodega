#!/usr/bin/env bash
#
# Despliega lo último de main en este VPS.
#
# Lo corre GitHub Actions por SSH en cada push (.github/workflows/desplegar.yml), y también se
# puede correr a mano: `bash /var/www/bodega/desplegar.sh`. Con TODO=1 rehace todo aunque no haya
# cambios (por ejemplo, después de tocar backend/.env).
#
# Despliega PHP (backend/) o Go (backend_go/), según quién esté atendiendo: eso lo decide
# backend_go/deploy/cambiar.sh. La app del teléfono (app_bodega/) no vive en el VPS. Si algo falla
# antes de las migraciones se detiene ahí y el sitio sigue con lo que ya tenía.

set -euo pipefail

# Todo dentro de una función: el `git pull` de abajo puede cambiar este mismo archivo mientras
# corre, y bash lee los scripts de a poco. Así ya está leído entero antes de empezar.
desplegar_go() {
  if ! cambio '^backend_go/'; then
    echo "== Sin cambios en backend_go"
    echo "Despliegue terminado: ${despues:0:7}"
    return
  fi

  bash "$RAIZ/backend_go/deploy/compilar.sh"

  echo "== Migraciones"
  (cd "$RAIZ/backend_go" && ./app migrate --force)
  chown -R www-data:www-data "$RAIZ/backend_go/storage"

  systemctl restart casero casero-vivo

  codigo=000
  for _ in $(seq 1 15); do
    codigo=$(curl -s -o /dev/null -w "%{http_code}" -H "Host: $DOMINIO" -H "Accept: application/json" \
      http://127.0.0.1:8040/api/auth/me || true)
    [ "$codigo" = 401 ] && break
    sleep 2
  done
  if [ "$codigo" != 401 ]; then
    echo "El sitio no respondió bien (código $codigo). Últimas líneas del registro:"
    journalctl -u casero -n 30 --no-pager || true
    exit 1
  fi
  echo "Sitio arriba (Go). Despliegue terminado: ${despues:0:7}"
}

main() {

RAIZ=/var/www/bodega
APP="$RAIZ/backend"
MODO=$(cat /etc/casero/modo 2>/dev/null || echo php)
DOMINIO=${DOMINIO:-bodega.brintech.tech}

cd "$RAIZ"

antes=$(git rev-parse HEAD)
# El repositorio puede dejar de traer backend/ antes de que este servidor pase a Go. En ese caso
# se guarda el PHP que está atendiendo y se repone después de bajar: el sitio no se queda sin él.
guardado=""
git fetch --quiet origin main
if [ "$MODO" = php ] && git cat-file -e HEAD:backend/artisan 2>/dev/null \
  && ! git cat-file -e origin/main:backend/artisan 2>/dev/null; then
  guardado=$(mktemp)
  git ls-files -z backend | tar --null -T - -cf "$guardado"
fi

# --ff-only: si alguien tocó el código en el VPS, falla en vez de pisarlo.
git pull --ff-only --quiet origin main
despues=$(git rev-parse HEAD)
echo "Versión: ${antes:0:7} -> ${despues:0:7}"

cambio() {
  [ "${TODO:-0}" = "1" ] && return 0
  git diff --name-only "$antes" "$despues" | grep -Eq "$1"
}

if [ -n "$guardado" ]; then
  tar -xf "$guardado"
  rm -f "$guardado"
  chown -R www-data:www-data "$APP/storage" "$APP/bootstrap/cache"
  echo "== main ya no trae backend/: este servidor conserva su copia de PHP y sigue igual"
  echo "Despliegue terminado: ${despues:0:7}"
  return
fi

if [ "$MODO" = go ]; then
  desplegar_go
  return
fi

if ! cambio '^backend/'; then
  echo "== Sin cambios en backend"
  echo "Despliegue terminado: ${despues:0:7}"
  return
fi

cd "$APP"

if [ ! -f .env ]; then
  echo "Falta backend/.env en el VPS. No se tocó nada: el sitio sigue igual."
  exit 1
fi

if cambio '^backend/composer\.(json|lock)'; then
  echo "== PHP: dependencias"
  composer install --no-dev --optimize-autoloader --no-interaction --quiet
fi

if cambio '^backend/package(-lock)?\.json'; then
  echo "== Web: dependencias"
  npm ci --no-audit --no-fund --loglevel=error
fi

if cambio '^backend/(resources/|package|vite\.config|tsconfig|public/)'; then
  echo "== Web: compilación"
  npm run build
fi

echo "== Migraciones"
php artisan migrate --force

echo "== Cachés"
php artisan config:cache
php artisan route:cache
php artisan view:cache
chown -R www-data:www-data storage bootstrap/cache

# Que de verdad responda: sin sesión lo normal es 401 (o 200/403/422). Un 5xx o nada es un fallo.
codigo=000
for _ in $(seq 1 15); do
  codigo=$(curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:8091/api/auth/me || true)
  case "$codigo" in 200|401|403|422) break ;; esac
  sleep 2
done
case "$codigo" in
  200|401|403|422) echo "Sitio arriba (código $codigo)." ;;
  *)
    echo "El sitio no respondió bien (código $codigo). Últimas líneas del registro:"
    tail -n 30 storage/logs/laravel.log 2>/dev/null || true
    exit 1
    ;;
esac

echo "Despliegue terminado: ${despues:0:7}"
}

main "$@"
exit
