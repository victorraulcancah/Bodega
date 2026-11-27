# API de Bodega (para la app móvil)

Base: `http://bodega.test/api` (en producción, tu dominio con **https**).
Envía siempre `Accept: application/json`.

## 1. Inicio de sesión (JWT)

| Método | Ruta | Uso |
|---|---|---|
| POST | `/auth/login` | `{ "email", "password" }` → `{ token, tipo: "Bearer", expira_en, usuario }` |
| GET | `/auth/me` | Usuario, empresa, situación y vencimiento |
| POST | `/auth/refresh` | Cambia el token por uno nuevo |
| POST | `/auth/logout` | Anula el token |

- En cada petición: `Authorization: Bearer <token>`.
- El token dura **60 minutos** (`expira_en` viene en segundos). Ante un `401`, llama una vez a `/auth/refresh`
  enviando el token vencido; se puede renovar hasta **14 días** después de iniciar sesión.
- Al renovar, **el token anterior deja de servir**: guarda el nuevo y no lances dos renovaciones a la vez.
- Guarda el token en almacenamiento seguro (`flutter_secure_storage`).

### Errores de acceso (`403` con `codigo`)

| `codigo` | Significado |
|---|---|
| `empresa_suspendida` | La empresa está suspendida |
| `suscripcion_vencida` | El alquiler venció |
| `usuario_inactivo` | Usuario desactivado |
| `sin_empresa` | El usuario no pertenece a una empresa |

Los errores de validación llegan como `422` con `errors: { "campo": ["mensaje"] }`.

## 2. Configuración SUNAT (solo el dueño)

`GET /facturacion/configuracion` → datos actuales o `null`. Nunca devuelve la clave SOL ni el certificado.

`POST /facturacion/configuracion` como **multipart/form-data**:

| Campo | Notas |
|---|---|
| `certificado` | Archivo `.pem` (clave privada + certificado, sin contraseña). Obligatorio la primera vez |
| `usuario_sol`, `clave_sol` | Obligatorios la primera vez; luego solo si cambian |
| `razon_social`, `nombre_comercial` | El nombre comercial es opcional |
| `direccion`, `ubigeo`, `departamento`, `provincia`, `distrito` | Domicilio fiscal; `ubigeo` de 6 dígitos |
| `entorno` | `beta` (pruebas, sin validez) o `produccion` |
| `ruc` | Solo si el administrador no registró el RUC de la empresa |

La respuesta incluye `advertencias` (por ejemplo, certificado de otro RUC).

Un `.pfx` / `.p12` se convierte así:

```
openssl pkcs12 -in certificado.pfx -out certificado.pem -nodes
```

### Series
Se crean solas: `F001`, `B001`, `FC01`/`BC01` (notas de crédito) y `FD01`/`BD01` (notas de débito).
Pruebas y producción numeran por separado.

- `GET /facturacion/series`
- `POST /facturacion/series` `{ "tipo": "boleta", "serie": "B001", "ultimo_numero": 150 }` → la siguiente será 151.

## 3. Emitir factura o boleta (dueño y vendedores)

`POST /comprobantes`

```json
{
  "tipo": "boleta",
  "referencia_externa": "uuid-generado-por-la-app",
  "cliente": { "num_doc": "45678912", "nombre": "Ana Pérez", "direccion": "opcional" },
  "forma_pago": "contado",
  "detalles": [
    { "codigo": "AR5", "descripcion": "Arroz 5 kg", "unidad": "NIU", "cantidad": 2, "precio": 24.90 },
    { "descripcion": "Papa", "unidad": "KGM", "cantidad": 2.5, "precio": 3.20, "tipo_igv": "exonerado" }
  ]
}
```

- `precio` **incluye IGV**; el backend calcula base, IGV y totales.
- `tipo_igv`: `gravado` (por defecto), `exonerado` o `inafecto`. Para regalos: `afectacion` (`"15"`, etc.) y
  `valor_gratuito` en lugar de `precio`.
- Factura: `cliente` con RUC y razón social. Boleta: el cliente es opcional hasta S/ 700.
- Crédito: `"forma_pago": "credito"` y `"cuotas": [{ "fecha": "AAAA-MM-DD", "monto": 100 }]` que sumen el total.
- **Envía siempre `referencia_externa`** (un UUID por venta). Si se corta la conexión y reintentas con la misma,
  recibes el comprobante ya creado (`200`) en vez de emitir otro (`201`).

La respuesta trae `data.sunat.estado`:

| Estado | Qué hacer |
|---|---|
| `aceptado` / `observado` | Válido. Imprime |
| `rechazado` | No vale: corrige y emite uno nuevo. Lee `sunat.mensaje` |
| `error` / `pendiente` | No llegó a SUNAT: `POST /comprobantes/{id}/enviar` más tarde |

## 4. Notas de crédito y débito

`POST /notas`

```json
{ "tipo": "nota_credito", "comprobante_id": 12, "motivo_codigo": "01", "referencia_externa": "uuid" }
```

- Solo sobre facturas o boletas **aceptadas**. Los motivos están en `GET /facturacion/catalogos`.
- Sin `detalles`, la nota de crédito repite todo el comprobante (motivos `01`, `02` y `06`).
- La nota de débito y las notas parciales necesitan `detalles` (mismo formato que arriba).
- La suma de notas de crédito no puede superar el total del comprobante.

## 5. Consultar e imprimir

| Ruta | Respuesta |
|---|---|
| `GET /comprobantes?tipo=&estado=&desde=&hasta=&buscar=&page=&por_pagina=` | Lista paginada |
| `GET /comprobantes/{id}` | Detalle, `hash`, texto del `qr` y enlaces |
| `GET /comprobantes/{id}/pdf?formato=ticket` | PDF de 80 mm con QR |
| `GET /comprobantes/{id}/pdf?formato=a4` | PDF A4 con QR |
| `GET /comprobantes/{id}/xml` | XML firmado |
| `GET /comprobantes/{id}/cdr` | Constancia de SUNAT (zip) |

Las descargas también necesitan `Authorization`.

## 6. Tiempo real (WebSocket)

Protocolo compatible con Pusher (en Flutter: paquetes como `dart_pusher_channels`).

- Dirección: `ws://bodega.test/app/<REVERB_APP_KEY>?protocol=7` (en producción, `wss://`).
- Autorizar el canal: `POST /api/broadcasting/auth` con el token y `{ "socket_id", "channel_name" }`.
- Canal: `private-empresa.{empresa_id}`. Cada bodega solo puede escuchar el suyo.

| Evento | Datos | Qué hacer |
|---|---|---|
| `comprobante.actualizado` | `id, tipo, numero_completo, total, estado, mensaje` | Actualizar la lista |
| `empresa.actualizada` | `id, estado` | Llamar a `/auth/me`; si responde `403`, cerrar sesión |

El tiempo real es solo un aviso: al reconectar, vuelve a consultar la API.
