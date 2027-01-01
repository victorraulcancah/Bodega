#!/usr/bin/env bash
# Pasa nginx de PHP a Go, o lo devuelve. Los dos usan la misma base de datos.
#   bash cambiar.sh go     los teléfonos pasan a Go
#   bash cambiar.sh php    vuelven a PHP
set -euo pipefail

main() {
RAIZ=${RAIZ:-/var/www/bodega}
NGINX_DIR=${NGINX_DIR:-/etc/nginx}
ESTADO=${ESTADO:-/etc/casero}
DOMINIO=${DOMINIO:-bodega.brintech.tech}
PUERTO=${PUERTO:-8040} PUERTO_VIVO=${PUERTO_VIVO:-8041}
GUARDADOS="$ESTADO/nginx-php"
NUEVO="$NGINX_DIR/sites-enabled/casero-go"
mkdir -p "$GUARDADOS" "$NGINX_DIR/snippets" "$NGINX_DIR/sites-available"

volver_a_php() {
  rm -f "$NUEVO"
  for f in "$GUARDADOS"/*; do
    if [ -e "$f" ] || [ -L "$f" ]; then mv "$f" "$NGINX_DIR/sites-enabled/"; fi
  done
  # Si nginx tiene otro problema se avisa, pero los sitios de PHP ya quedaron en su lugar.
  if nginx -t; then systemctl reload nginx; else echo "Revisa nginx: nginx -t"; fi
  echo php > "$ESTADO/modo"
}

case "${1:-}" in
  php)
    volver_a_php
    echo "Listo: de nuevo atiende PHP."
    return
    ;;
  go) ;;
  *) echo "Uso: bash cambiar.sh go|php"; exit 1 ;;
esac

[ "$(cat "$ESTADO/modo" 2>/dev/null || echo php)" = go ] && { echo "Ya atiende Go."; return; }
[ -f "$RAIZ/backend_go/.env" ] || { echo "Primero corre instalar.sh"; exit 1; }

# Lo último que se haya bajado, probado antes de tocar nginx.
bash "$RAIZ/backend_go/deploy/compilar.sh"
(cd "$RAIZ/backend_go" && ./app migrate --force)
chown -R www-data:www-data "$RAIZ/backend_go/storage"
systemctl restart casero casero-vivo
sleep 3
codigo=$(curl -s -o /dev/null -w '%{http_code}' -H "Host: $DOMINIO" -H 'Accept: application/json' \
  "http://127.0.0.1:$PUERTO/api/auth/me" || true)
[ "$codigo" = 401 ] || { echo "Go no responde bien ($codigo). No se cambió nada."; exit 1; }

sitios=()
for f in "$NGINX_DIR"/sites-enabled/*; do
  if grep -q "$RAIZ/backend/public" "$f" 2>/dev/null; then sitios+=("$f"); fi
done
[ ${#sitios[@]} -gt 0 ] || { echo "No encontré el sitio de PHP en nginx. No se cambió nada."; exit 1; }

# El certificado que ya puso certbot, con sus mismas líneas.
certificado=$(grep -hE '^[[:space:]]*(ssl_certificate|ssl_certificate_key|ssl_dhparam|include[[:space:]]+/etc/letsencrypt)' \
  "${sitios[@]}" | sed -e 's/#.*//' -e 's/^[[:space:]]*/    /' -e 's/[[:space:]]*$//' | sort -u || true)

cat > "$NGINX_DIR/snippets/casero-go.conf" <<NGINX
client_max_body_size 10m;

# Las listas viajan comprimidas.
gzip on;
gzip_proxied any;
gzip_min_length 1024;
gzip_types application/json application/javascript text/css image/svg+xml;

location /app/ {
    proxy_pass http://127.0.0.1:$PUERTO_VIVO;
    proxy_http_version 1.1;
    proxy_set_header Upgrade \$http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Host \$host;
    proxy_read_timeout 3600s;
}
location /apps/ {
    proxy_pass http://127.0.0.1:$PUERTO_VIVO;
    proxy_set_header Host \$host;
}
location / {
    proxy_pass http://127.0.0.1:$PUERTO;
    proxy_set_header Host \$casero_host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto \$scheme;
}
NGINX

{
  if [ -n "$certificado" ]; then
    cat <<NGINX
server {
    listen 80;
    server_name $DOMINIO;
    return 301 https://\$host\$request_uri;
}
server {
    listen 443 ssl;
    server_name $DOMINIO;
$certificado
    set \$casero_host \$host;
    include snippets/casero-go.conf;
}
NGINX
  else
    cat <<NGINX
server {
    listen 80;
    server_name $DOMINIO;
    set \$casero_host \$host;
    include snippets/casero-go.conf;
}
NGINX
  fi
  # La entrada antigua por IP y puerto sigue sirviendo: Go solo atiende su dominio.
  cat <<NGINX
server {
    listen 8091;
    listen [::]:8091;
    server_name _;
    set \$casero_host $DOMINIO;
    include snippets/casero-go.conf;
}
NGINX
} > "$NGINX_DIR/sites-available/casero-go"

mv "${sitios[@]}" "$GUARDADOS/"
ln -sf "$NGINX_DIR/sites-available/casero-go" "$NUEVO"
if ! nginx -t; then
  volver_a_php
  echo "La configuración no pasó la prueba de nginx. Quedó PHP."
  exit 1
fi
systemctl reload nginx
sleep 2

esquema=http
[ -n "$certificado" ] && esquema=https
codigo=$(curl -s -o /dev/null -w '%{http_code}' -H 'Accept: application/json' --resolve "$DOMINIO:443:127.0.0.1" \
  --resolve "$DOMINIO:80:127.0.0.1" "$esquema://$DOMINIO/api/auth/me" || true)
if [ "$codigo" != 401 ]; then
  volver_a_php
  echo "Por nginx no respondió bien ($codigo). Volví a PHP."
  exit 1
fi
echo go > "$ESTADO/modo"

clave=$(sed -n 's/^REVERB_APP_KEY=//p' "$RAIZ/backend_go/.env" | tr -d '"'\''\r')
vivo=$(curl -s -i -N -m 5 --http1.1 --resolve "$DOMINIO:443:127.0.0.1" --resolve "$DOMINIO:80:127.0.0.1" \
  -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
  -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' "$esquema://$DOMINIO/app/$clave?protocol=7" 2>/dev/null | head -1 || true)
case "$vivo" in
  *101*) echo "Tiempo real: conecta." ;;
  *) echo "OJO: el tiempo real no conectó. La app funciona, pero no se actualiza sola." ;;
esac

echo "LISTO: atiende Go. Para volver:  bash $RAIZ/backend_go/deploy/cambiar.sh php"
}

main "$@"
