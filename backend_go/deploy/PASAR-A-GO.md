# Pasar el servidor de PHP a Go

PHP y Go usan la misma base de datos. Go solo agrega dos tablas de caché, así que se puede
volver a PHP en cualquier momento con un comando.

## Antes

- `backend` ya puede faltar en el repositorio: mientras el servidor atienda PHP, `desplegar.sh`
  le conserva su copia.
- `backend/.env` del servidor no se toca: de ahí salen las claves de Go (la misma `APP_KEY`).

## 1. En tu PC: subir los scripts

```powershell
git -C C:\laragon\www\Bodega add backend_go desplegar.sh
git -C C:\laragon\www\Bodega commit -m "feat: despliegue de Go"
git -C C:\laragon\www\Bodega push
git -C C:\laragon\www\Bodega push origin go:main
```

El último sube todo a `main`, también el borrado de `backend`. El despliegue baja el código y deja
PHP atendiendo como está.

## 2. En el VPS: instalar al lado

```bash
bash /var/www/bodega/backend_go/deploy/instalar.sh
```

Compila, copia la base de datos a `/root/`, crea el `.env` de Go y levanta Go en los puertos
8040 y 8041. Los teléfonos siguen con PHP. La primera vez tarda varios minutos.

## 3. En el VPS: cambiar (en una hora sin ventas)

```bash
bash /var/www/bodega/backend_go/deploy/cambiar.sh go
```

Si Go o nginx no responden bien, vuelve solo a PHP.

Después, en el teléfono:

1. Ingresar (puede pedir la contraseña de nuevo).
2. Hacer una venta y ver que otro teléfono se actualiza solo.
3. Emitir una boleta. **La facturación de Go no se ha probado contra la SUNAT.**

## Redis (cuando haga falta)

El resumen ya se guarda en caché y se renueva con cada cambio de la bodega; por defecto en la base
de datos. Con muchas bodegas, pasarlo a Redis es instalarlo y cambiar una línea:

```bash
apt install -y redis-server
sed -i 's/^CACHE_STORE=.*/CACHE_STORE=redis/' /var/www/bodega/backend_go/.env
systemctl restart casero
```

Desde entonces Redis tiene que estar encendido: ahí quedan también los límites de intentos de
ingreso. Para volver, `CACHE_STORE=database`.

## Volver a PHP

```bash
bash /var/www/bodega/backend_go/deploy/cambiar.sh php
```

## Después

Con Go atendiendo, cada push a `main` compila y reinicia Go. Cuando lleve unos días bien, en el VPS
se puede borrar `/var/www/bodega/backend` (guarda antes su `.env`).
