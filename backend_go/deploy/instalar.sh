#!/usr/bin/env bash
# Deja Casero en Go corriendo AL LADO de PHP, sin que ningún teléfono lo use todavía.
# Se corre una vez en el VPS, como root. Para pasar a Go: deploy/cambiar.sh go
set -euo pipefail

RAIZ=${RAIZ:-/var/www/bodega}
GO_DIR="$RAIZ/backend_go"
export DOMINIO=${DOMINIO:-bodega.brintech.tech}
export PUERTO=${PUERTO:-8040} PUERTO_VIVO=${PUERTO_VIVO:-8041}

[ -f "$RAIZ/backend/.env" ] || { echo "No está $RAIZ/backend/.env: de ahí salen las claves."; exit 1; }

# Si ya está instalado, los puertos son suyos.
if ! systemctl is-active --quiet casero; then
  for p in "$PUERTO" "$PUERTO_VIVO"; do
    if ss -ltn | grep -q ":$p "; then
      echo "El puerto $p está ocupado por otro programa. No se instaló nada."
      exit 1
    fi
  done
fi

if [ ! -f "$GO_DIR/.env" ]; then
  python3 "$GO_DIR/deploy/crear-env.py" "$RAIZ/backend/.env" "$GO_DIR/.env.example" "$GO_DIR/.env"
fi
chown root:www-data "$GO_DIR/.env"
chmod 640 "$GO_DIR/.env"

bash "$GO_DIR/deploy/compilar.sh"

echo "== Copia de la base de datos"
dato() { sed -n "s/^$1=//p" "$RAIZ/backend/.env" | tail -1 | sed -e 's/\r$//' -e 's/^["'\'']//' -e 's/["'\'']$//'; }
respaldo="/root/casero-antes-de-go-$(date +%Y%m%d-%H%M%S).sql.gz"
(umask 077; MYSQL_PWD="$(dato DB_PASSWORD)" mysqldump --single-transaction --no-tablespaces \
  -h "$(dato DB_HOST)" -u "$(dato DB_USERNAME)" "$(dato DB_DATABASE)" | gzip > "$respaldo")
echo "Guardada en $respaldo"

echo "== Tablas nuevas (solo las de caché de Go)"
(cd "$GO_DIR" && ./app migrate --force)
chown -R www-data:www-data "$GO_DIR/storage"

echo "== Servicios"
servicio() { # nombre, descripción, comando
  cat > "/etc/systemd/system/$1.service" <<UNIT
[Unit]
Description=$2
After=network.target mysql.service

[Service]
User=www-data
WorkingDirectory=$GO_DIR
ExecStart=$GO_DIR/app $3
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
UNIT
}
servicio casero "Casero (Go)" serve
servicio casero-vivo "Casero: tiempo real" reverb:start
systemctl daemon-reload
systemctl enable casero casero-vivo
systemctl restart casero casero-vivo
sleep 3

codigo=$(curl -s -o /dev/null -w '%{http_code}' -H "Host: $DOMINIO" -H 'Accept: application/json' \
  "http://127.0.0.1:$PUERTO/api/auth/me" || true)
echo "Go responde: $codigo (lo correcto es 401). Tiempo real: $(systemctl is-active casero-vivo)"
[ "$codigo" = 401 ] || { journalctl -u casero -n 30 --no-pager; exit 1; }

echo "LISTO. PHP sigue atendiendo igual que antes."
echo "Para pasar a Go:  bash $GO_DIR/deploy/cambiar.sh go"
