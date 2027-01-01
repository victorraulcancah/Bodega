# Casero — servidor

API para la app del teléfono y panel web del proveedor, en [Laravel para Go](https://go.laravel.com).
La app está en `../app_bodega` y no tiene reglas propias: todo se decide aquí.

- Rutas de la API: [docs/API.md](docs/API.md)
- Reglas de cada plan: `planes/planes.go` · Permisos: `permisos/permisos.go`

## En tu PC

Hace falta Go, Node y MySQL (en Laragon) con una base `bodega`.

```bash
cp .env.example .env      # y completa DATABASE_URL, APP_KEY, JWT_SECRET, SUPERADMIN_*
npm install
go run . migrate
go run . db:seed          # cuenta del proveedor
go run . db:seed demo     # bodega de prueba: dueno@bodega.test y vendedor@bodega.test (DEMO_PASSWORD)
npm run dev               # servidor, cola y web
```

### Tiempo real

Para que los teléfonos se actualicen solos, en el `.env` pon `BROADCAST_CONNECTION=reverb`
con `REVERB_APP_ID`, `REVERB_APP_KEY` y `REVERB_APP_SECRET`, y en otra terminal:

```bash
go run . reverb:start
```

## Pruebas

```bash
go test ./...
```

Usan SQLite en memoria. Para probarlas contra MySQL, define `TEST_DATABASE_URL` con una base vacía
(se borra en cada corrida). Nunca llaman a SUNAT ni a apisperu: usan respuestas simuladas.

## En el servidor

Cómo pasar de PHP a Go y cómo volver: [deploy/PASAR-A-GO.md](deploy/PASAR-A-GO.md).

Al pasar de la versión PHP, el `.env` debe conservar la **misma `APP_KEY`**: con ella están cifrados
la clave SOL y el certificado de cada bodega. También `JWT_SECRET`, para no cerrar las sesiones.
