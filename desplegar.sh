#!/usr/bin/env bash
#
# Despliega lo último de main en este VPS.
#
# Lo corre GitHub Actions por SSH en cada push (.github/workflows/desplegar.yml), y también se
# puede correr a mano: `bash /var/www/bodega/desplegar.sh`. Con TODO=1 rehace todo aunque no haya
# cambios (por ejemplo, después de tocar backend/.env).
#
# Solo mira backend/: la app del teléfono (app_bodega/) no vive en el VPS. Si algo falla antes de
# las migraciones se detiene ahí y el sitio sigue con lo que ya tenía.

set -euo pipefail

# Todo dentro de una función: el `git pull` de abajo puede cambiar este mismo archivo mientras
# corre, y bash lee los scripts de a poco. Así ya está leído entero antes de empezar.
main() {

RAIZ=/var/www/bodega
APP="$RAIZ/backend"

cd "$RAIZ"

antes=$(git rev-parse HEAD)
# --ff-only: si alguien tocó el código en el VPS, falla en vez de pisarlo.
git pull --ff-only --quiet origin main
despues=$(git rev-parse HEAD)
echo "Versión: ${antes:0:7} -> ${despues:0:7}"

cambio() {
  [ "${TODO:-0}" = "1" ] && return 0
  git diff --name-only "$antes" "$despues" | grep -Eq "$1"
}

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
