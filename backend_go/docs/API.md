# API de Bodega (para la app móvil)

Base: `http://bodega.test/api` (en producción, tu dominio con **https**).
Envía siempre `Accept: application/json`.

## 1. Inicio de sesión (JWT)

| Método | Ruta | Uso |
|---|---|---|
| POST | `/auth/login` | `{ "email", "password" }` → `{ token, tipo: "Bearer", expira_en, usuario }` |
| GET | `/auth/me` | Usuario, empresa, vencimiento, `rol_nombre` y `permisos` |
| PUT | `/auth/perfil` | `{ "name" }`: cambia tu nombre |
| PUT | `/auth/password` | `{ "actual", "password" }` (mínimo 8) |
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

## 6. Productos, marcas y códigos de barras

Las reglas (stock, costo promedio, precios y vuelto) las calcula **el servidor**: la app solo muestra y envía datos.
Cada ruta pide un permiso (ver «Roles y permisos»).

| Método | Ruta | Uso |
|---|---|---|
| GET | `/clasificaciones?tipo=marca` | Marcas con sus `hijas` (submarcas). `tipo=categoria` para categorías |
| POST | `/clasificaciones` | `{ "tipo", "nombre", "padre_id"? }` → `201`; `200` si ya existía |
| GET | `/productos?buscar=&por_pagina=&desde=` | Busca por nombre, marca, categoría o código. La respuesta trae `ahora` y `activos`; con `desde=<ahora anterior>` devuelve solo lo cambiado, y si `activos` no cuadra hay que pedirlo todo |
| GET | `/productos/{id}` | Un producto con sus presentaciones |
| GET | `/productos/codigo/{codigo}` | Producto del código leído + `presentacion_id`; `404` si nadie lo tiene |
| POST | `/productos` | Crea un producto |
| PUT | `/presentaciones/{id}/codigo` | `{ "codigo_barras" }` |
| GET | `/productos/{id}/movimientos` | Kardex, del más reciente al más antiguo |

```json
{
  "nombre": "Arroz a granel",
  "categoria_id": 1, "subcategoria_id": 2, "marca_id": 3, "submarca_id": null,
  "unidad_base": "kilogramo",
  "presentaciones": [
    { "nombre": "Kilo", "factor": 1, "se_compra": false, "se_vende": true, "precio_venta": 4.20 },
    { "nombre": "¼ kg", "factor": 0.25, "se_compra": false, "se_vende": true, "precio_venta": 1.20 },
    { "nombre": "Saco 50 kg", "factor": 50, "se_compra": true, "se_vende": true, "precio_venta": 185,
      "codigo_sunat": "SA", "codigo_barras": "7750000000014" }
  ]
}
```

- `unidad_base`: `unidad`, `kilogramo`, `litro` o `metro`. El `stock` va siempre en esa unidad.
- Debe haber **una** presentación con `factor` 1. Las de factor menor que 1 son precios de fracciones.
- Al menos una presentación se vende y al menos una se compra.

## 7. Compras

| Método | Ruta | Uso |
|---|---|---|
| POST | `/compras/cotizar` | Cómo quedarían stock y costo, sin guardar |
| POST | `/compras` | Recibe la mercadería |
| GET | `/compras?desde=&hasta=` | Historial |
| GET | `/compras/{id}` | Detalle |

```json
{ "referencia_externa": "celular1-0007",
  "lineas": [ { "presentacion_id": 5, "cantidad": 3, "costo_unitario": 165 } ] }
```

## 8. Ventas

| Método | Ruta | Uso |
|---|---|---|
| POST | `/ventas/cotizar` | Total, ganancia y stock que quedaría, sin guardar (solo `lineas`) |
| POST | `/ventas` | Cobra y guarda la nota de venta (`NV-000001`) |
| GET | `/ventas?desde=&hasta=&medio_pago_id=` | Ventas y `resumen` (cantidad, total, ganancia) |
| GET | `/ventas/{id}` | Detalle |

```json
{
  "referencia_externa": "celular1-0008",
  "medio_pago_id": 1,
  "recibido": 50,
  "lineas": [
    { "presentacion_id": 8, "cantidad": 1 },
    { "producto_id": 1, "suelto": { "modo": "chica", "valor": 300, "redondear": true } }
  ]
}
```

- Línea por empaque: `presentacion_id`, `cantidad` y, si se rebaja, `precio` por cada uno.
- Línea suelta: `modo` = `medida` (kilos o litros), `chica` (gramos, ml, cm) o `monto` (soles que pide el cliente).
- `medio_pago_id`: uno activo de la bodega (ver «Medios de pago»). Si es de tipo `efectivo` exige `recibido` y la
  respuesta trae `vuelto`; si es `credito` exige `cliente`. La respuesta trae `medio_pago: { id, nombre, tipo }`.
- Si la caja está abierta, la venta queda en ese turno.
- Sin `comprobante` la venta queda como **nota de venta** y no se envía a SUNAT.

### Boleta o factura de una venta

Se pide al cobrar (campo `comprobante` en `POST /ventas`) o después, con `POST /ventas/{id}/comprobante`
(`{ "comprobante": { … } }`). Necesita el permiso `comprobantes.emitir`.

```json
"comprobante": {
  "tipo": "factura",
  "cliente": { "num_doc": "20123456789", "nombre": "CLIENTE SAC", "direccion": null },
  "vence": "2026-12-15"
}
```

- Las líneas y los importes salen de la venta: no se vuelven a enviar ni se descuenta stock otra vez.
- Los precios incluyen IGV. Cada producto dice cómo se declara (`tipo_igv`: `gravado`, `exonerado` o `inafecto`;
  sin indicarlo es gravado) y queda anotado en la venta.
- La factura exige RUC y razón social; la boleta, identificar al cliente desde S/ 700.
- `vence` (posterior a hoy) solo hace falta en la factura de una venta fiada.
- Si no se puede emitir (sin configuración, datos del cliente), **tampoco se guarda la venta**.
- Si SUNAT no responde, la venta y el comprobante quedan guardados: `POST /comprobantes/{id}/enviar`.
- La venta trae `comprobante: { id, tipo, numero_completo, estado, mensaje }` o `null`. Una venta tiene un solo
  comprobante vigente; si SUNAT lo rechaza se puede emitir otro.
- `GET /facturacion/catalogos` dice si la bodega puede emitir: `disponible`, `motivo` y `entorno`.
- Compras y ventas son **todo o nada**: si una línea falla, llega `422` en `errors["lineas.N"]` y no cambia el stock.
- Envía una `referencia_externa` única por operación: si la app reintenta, recibe `200` con la ya guardada.

## 9. Roles y permisos

- El **superadministrador** crea cada bodega con la cuenta de su dueño desde el panel web.
- El **dueño** tiene todos los permisos. Crea roles y usuarios: estas rutas son **solo suyas**.
- La app muestra pantallas y botones según `permisos` de `/auth/me`; el servidor vuelve a revisarlos en cada petición,
  así que un cambio de rol se aplica al instante.

| Método | Ruta | Uso |
|---|---|---|
| GET | `/permisos` | Módulos y acciones que se pueden repartir |
| GET | `/roles` | Roles de la bodega y cuántos usuarios tiene cada uno |
| POST | `/roles` | `{ "nombre", "permisos": ["ventas.crear", "productos.ver"] }` |
| PUT | `/roles/{id}` | Igual que crear |
| DELETE | `/roles/{id}` | Solo si nadie lo usa |
| GET | `/usuarios` | El dueño y sus usuarios |
| POST | `/usuarios` | `{ "name", "email", "password", "rol_id" }` |
| PUT | `/usuarios/{id}` | `{ "name"?, "rol_id"?, "activo"?, "password"? }` |

| Permiso | Permite |
|---|---|
| `<modulo>.ver` | Ver esa pantalla (`dashboard`, `ventas`, `compras`, `almacen`, `kardex`, `lista-de-precios`, `caja`, `cuentas-por-cobrar`, `cuentas-por-pagar`, `metodos-de-pago`, `clientes`, `proveedores`, `productos`, `comprobantes`) |
| `ganancias.ver` | Ver costos y ganancias; sin él llegan como `null` |
| `ventas.crear` | Vender y cotizar |
| `ventas.rebajar` | Cobrar un precio distinto al de lista |
| `ventas.editar` | Corregir ventas ya cobradas |
| `ventas.descontar` | Dar descuentos y regalar productos |
| `compras.crear` | Registrar compras |
| `productos.crear` | Crear productos, marcas, categorías y asignar códigos |
| `comprobantes.emitir` | Emitir boletas, facturas y notas |
| `caja.abrir` | Abrir y cerrar la caja |
| `caja.movimientos` | Registrar ingresos y egresos |
| `metodos-de-pago.crear` | Crear y cambiar medios de pago |

El catálogo completo está en `permisos/permisos.go`. Un usuario sin rol puede vender y consultar (`sin_rol`).

## 10. Medios de pago

Cada bodega empieza con Efectivo, Yape, Plin y Fiado, y crea los suyos.

| Método | Ruta | Permiso |
|---|---|---|
| GET | `/medios-pago` (`?todos=1` incluye los apagados) | `ventas.crear` o `metodos-de-pago.ver` |
| POST | `/medios-pago` `{ "nombre", "tipo", "detalle"? }` | `metodos-de-pago.crear` |
| PUT | `/medios-pago/{id}` `{ "nombre"?, "detalle"?, "activo"? }` | `metodos-de-pago.crear` |

- `tipo`: `efectivo` (entra a la caja, da vuelto), `digital` (no entra a la caja) o `credito` (fiado). No se cambia.
- No se borran: se apagan. Siempre queda al menos uno en efectivo.
- `detalle`: lo que el cliente necesita saber (número de Yape, cuenta).

## 11. Caja

Una caja abierta por bodega. Solo el efectivo se espera en el cajón:
`esperado = apertura + cobros en efectivo + ingresos - egresos`.

| Método | Ruta | Permiso |
|---|---|---|
| GET | `/caja` | `caja.ver` — `data` es `null` si está cerrada |
| POST | `/caja/abrir` `{ "monto_apertura" }` | `caja.abrir` |
| POST | `/caja/movimientos` `{ "caja_id", "tipo": "ingreso"\|"egreso", "monto", "motivo", "referencia_externa"? }` | `caja.movimientos` |
| POST | `/caja/cerrar` `{ "caja_id", "monto_contado", "observacion"? }` | `caja.abrir` |
| GET | `/cajas` y `/cajas/{id}` | `caja.ver` — turnos cerrados |

- Se envía `caja_id` para no mover ni cerrar otra caja distinta a la que se ve en pantalla.
- Un egreso no puede superar el efectivo esperado.
- `diferencia` al cerrar: positiva sobra, negativa falta.
- Las compras **no** descuentan la caja solas: si se pagan con ese dinero, se anota un egreso.

## 12. Tiempo real (WebSocket)

Protocolo compatible con Pusher (en Flutter: paquetes como `dart_pusher_channels`).

- Dirección: `ws://bodega.test/app/<REVERB_APP_KEY>?protocol=7` (en producción, `wss://`).
- Autorizar el canal: `POST /api/broadcasting/auth` con el token y `{ "socket_id", "channel_name" }`.
- Canal: `private-empresa.{empresa_id}`. Cada bodega solo puede escuchar el suyo.

| Evento | Datos | Qué hacer |
|---|---|---|
| `comprobante.actualizado` | `id, tipo, numero_completo, total, estado, mensaje` | Actualizar la lista |
| `stock.actualizado` | `productos: [{ id, stock }]` | Refrescar el stock; si llega vacío, volver a consultar |
| `empresa.actualizada` | `id, estado` | Llamar a `/auth/me`; si responde `403`, cerrar sesión |

El tiempo real es solo un aviso: al reconectar, vuelve a consultar la API.

## 13. Anular, editar y eliminar

| Método | Ruta | Permiso |
|---|---|---|
| POST | `/ventas/{id}/anular` `{ "motivo" }` | `ventas.anular` |
| POST | `/compras/{id}/anular` `{ "motivo" }` | `compras.anular` |
| POST | `/caja/movimientos/{id}/anular` | `caja.movimientos` |
| PUT / DELETE | `/productos/{id}` | `productos.editar` |
| PUT / DELETE | `/clasificaciones/{id}` | `productos.editar` |
| DELETE | `/medios-pago/{id}` | `metodos-de-pago.crear` |
| PUT | `/presentaciones/{id}/precio` `{ "precio_venta" }` | `lista-de-precios.editar` o `productos.editar` |
| POST | `/productos/{id}/ajustes` `{ "stock", "motivo" }` | `almacen.ajustar` |

- **Anular una venta** devuelve el stock a su costo de entonces. El efectivo deja de contar en el turno abierto o,
  si el turno ya se cerró, sale de la caja actual. Con boleta o factura aceptada emite la nota de crédito; si aún no
  llegó a SUNAT hay que enviarla primero. Repetir la anulación reintenta una nota rechazada.
- **Anular una compra** saca el stock (si ya se vendió, no se puede) y borra su deuda.
- No se anula una venta o compra con cobros o pagos registrados: primero se anulan esos.
- Un producto con stock no se elimina. Con historial solo sale de la venta; si nunca se movió, se borra.

## 14. Clientes, proveedores y cuentas

| Método | Ruta | Uso |
|---|---|---|
| GET / POST | `/clientes`, `/proveedores` | Listar (`?buscar=`) y crear |
| PUT / DELETE | `/clientes/{id}`, `/proveedores/{id}` | Cambiar y eliminar (con historial se oculta) |
| GET | `/cuentas-por-cobrar`, `/cuentas-por-pagar` | `total` y `cuentas` por persona, con sus documentos y abonos |
| POST | `/cuentas-por-cobrar/cobros`, `/cuentas-por-pagar/pagos` | `{ "contacto_id", "monto", "medio_pago_id", "de_caja"?, "referencia_externa" }` |
| POST | `/abonos/{id}/anular` | Anula un cobro o un pago |
| POST / DELETE | `/cuentas-por-pagar/deudas` | Deuda anotada a mano |

- El abono se reparte desde la cuenta más antigua. El cobro en efectivo entra a la caja abierta; un pago sale de ella
  solo con `de_caja`.
- Lo fiado y las boletas con documento crean el cliente solos. `POST /ventas` acepta `cliente_id`.
- `POST /compras` acepta `proveedor_id`, `credito` y `vence`.

## 15. Kardex y reportes

| Método | Ruta | Permiso |
|---|---|---|
| GET | `/movimientos?producto_id=&tipo=&desde=&hasta=` | `kardex.ver` |
| GET | `/almacen/resumen` | `almacen.ver` |
| GET | `/reportes/ganancias?desde=&hasta=` | `ganancias.ver` |
| GET | `/reportes/dashboard` | `dashboard.ver` (cada cifra es `null` si el rol no la ve) |

Los tipos de movimiento son `compra`, `venta`, `anulacion_venta`, `anulacion_compra`, `correccion_venta` y `ajuste`
(con signo).

## 16. Imprimir y escuchar cambios

- `GET /ventas/{id}/pdf?formato=ticket|a4`: la nota de venta (permiso `ventas.ver` o `ventas.crear`).
- `GET /tiempo-real`: `{ "clave", "puerto", "seguro", "canal" }` para conectarse a Reverb en el mismo servidor, o
  `data: null` si no está configurado. El canal se autoriza en `POST /broadcasting/auth`.
- Además, cualquier cosa que se guarde, cambie o borre en la bodega avisa `datos.actualizados` con `{ "modulo": "clientes" }` (el primer tramo de la ruta: `productos`, `caja`, `usuarios`…).
- Para que lleguen los avisos Reverb debe estar encendido: `go run . reverb:start` (en el servidor, `./app reverb:start`).

## 17. Corregir lo cobrado

| Método | Ruta | Permiso |
|---|---|---|
| POST | `/ventas/{id}/cotizar` | `ventas.editar`: cómo quedaría, con `del_turno` |
| PUT | `/ventas/{id}` | `ventas.editar` |
| PUT | `/abonos/{id}` | `cuentas-por-cobrar.cobrar` o `cuentas-por-pagar.pagar` |
| GET | `/cuentas-por-cobrar?estado=pagadas`, `/cuentas-por-pagar?estado=pagadas` | `.ver`: lo que ya se terminó de pagar |

**Venta.** Solo notas de venta vigentes; con boleta o factura se anula y se vuelve a cobrar. El cuerpo es como el de
`POST /ventas` (sin `comprobante`) y cada línea es:

- una que ya tenía: `{ "linea_id" }`, con `cantidad` o `precio` si cambian (mantiene su precio; lo suelto no cambia:
  se quita y se agrega de nuevo);
- una nueva: igual que al vender.

Las que no se envían vuelven al stock. La respuesta trae `cambios` (quién, cuándo, total y medio anteriores). Si ya se
cobró parte de un fiado, debe seguir fiado al mismo cliente y no bajar de lo cobrado.

**Abono.** `{ "monto", "medio_pago_id", "de_caja"?, "referencia_externa" }`. Queda un abono nuevo y el anterior anulado.

**Caja.** Si la venta o el abono son del turno abierto, la caja se ajusta sola. Si son de otro, ese turno no cambia y
la diferencia en efectivo entra o sale del actual, salvo que se envíe `"mover_caja": false` (solo estaba mal anotado).

## 18. Descuentos y regalos

Piden el permiso `ventas.descontar`. Valen en `POST /ventas/cotizar`, `POST /ventas` y, para lo que se agrega, en
`POST /ventas/{id}/cotizar` y `PUT /ventas/{id}`.

- **Por línea:** `"descuento": { "tipo": "monto" | "porcentaje", "valor": 5 }` rebaja esa línea. Con `"regalo": true`
  se entrega sin cobrar (no lleva descuento).
- **A toda la venta:** `"descuento": { "tipo", "valor" }` en la raíz del pedido; se reparte entre las líneas que se
  cobran, en proporción a lo que valen, y suma lo mismo.
- Un descuento debe ser menor que lo que vale (no puede ser todo: para eso está el regalo) y la venta debe quedar con
  algo por cobrar.
- La respuesta de venta y de cotización trae `subtotal` (lo que valdría sin descuentos), `descuento` (lo rebajado) y
  `regalos` (lo que valen lo regalado). Cada línea trae `descuento` (lo rebajado, o lo que vale si es regalo) y
  `regalo`.
- Lo regalado sale del stock y cuesta (baja la ganancia). En la boleta o factura se declara como operación gratuita
  (bonificación); lo rebajado se declara al precio ya descontado.
- Al corregir una venta, lo que cambia de cantidad conserva su descuento en proporción.
## 19. Consultar DNI y RUC

`GET /api/documentos/{numero}` (8 dígitos: DNI; 11: RUC). Para quien puede vender,
comprar o registrar clientes y proveedores. El panel del superadministrador usa
`GET /api/admin/documentos/{numero}`. Máximo 30 consultas por minuto.

```json
{ "data": { "tipo": "RUC", "numero": "20131312955", "nombre": "...", "nombre_comercial": null,
            "direccion": "...", "estado": "ACTIVO", "condicion": "HABIDO",
            "ubigeo": "150101", "departamento": "LIMA", "provincia": "LIMA", "distrito": "LIMA" } }
```

Un DNI solo trae `nombre`. Si no se encuentra o el servicio no responde, contesta
422 con el motivo en `errors.numero`: se escribe a mano.

Usa [apisperu.com](https://apisperu.com). La clave va en `APISPERU_TOKEN` del `.env`
del servidor (nunca en la app ni en el repositorio). Lo encontrado se guarda en caché
(RUC 7 días, DNI 90) para no gastar dos consultas por el mismo número.
## 20. Estado de cuenta, anticipos y línea de crédito

Todo es por cliente y cada ruta responde el estado de cuenta como quedó:
`deuda`, `a_favor`, `disponible` (null sin tope) y `movimientos` con `fecha`,
`concepto`, `cargo`, `abono` y `saldo` (negativo: a favor del cliente).

| Ruta | Permiso | Cuerpo |
|---|---|---|
| `GET clientes/{id}/estado-de-cuenta` | `cuentas-por-cobrar.ver` | |
| `GET clientes/{id}/estado-de-cuenta/pdf` | `cuentas-por-cobrar.ver` | |
| `POST clientes/{id}/anticipos` | `cuentas-por-cobrar.cobrar` | `monto`, `medio_pago_id`, `referencia_externa` |
| `POST clientes/{id}/devoluciones` | `cuentas-por-cobrar.cobrar` | lo mismo y `de_caja` |
| `PUT clientes/{id}/linea-de-credito` | `cuentas-por-cobrar.credito` | `limite_credito` (null: sin tope; 0: no se le fía) |

- Un anticipo paga primero lo que el cliente debe; lo que sobra queda a su favor
  y se descuenta solo cuando lleva fiado. En efectivo entra a la caja abierta.
- Lo cubierto con anticipo aparece como un cobro con `de_anticipo`: no se edita,
  se puede anular. Al anular o corregir la venta, vuelve a su favor.
- Una venta fiada que pase la línea responde 422 en `cliente` y no se guarda.
- Una factura fiada pone en la cuota solo lo que falta pagar.
- `GET cuentas-por-cobrar` trae además `a_favor`: los clientes con saldo.
- El anticipo no emite comprobante propio ante SUNAT.

`GET facturacion/ubigeos` (dueño) lista los distritos con su código; al guardar
la configuración basta enviar `ubigeo`: el servidor pone departamento, provincia
y distrito.
## 21. Planes de alquiler

Cada bodega tiene un `plan` (`basico`, `bodega` o `minimarket`) que elige el
superadmin al registrarla o editarla (`plan` en `POST/PUT admin/empresas`; las que
ya existían quedaron en `minimarket`). Los planes y sus topes están en
`planes/planes.go`.

| | Básico S/ 30 | Bodega S/ 50 | Minimarket S/ 80 |
|---|---|---|---|
| Usuarios activos (con el dueño) | 2 | 4 | 8 |
| Productos activos | 500 | 2,000 | 10,000 |
| Comprobantes SUNAT al mes | 100 | 400 | 1,500 |
| Consultas de DNI/RUC al mes | 30 | 100 | 400 |
| Compras, proveedores, cuentas por pagar | no | sí | sí |
| Estado de cuenta, anticipos, línea de crédito | no | sí | sí |

- Al llegar a un tope la API responde **403** con `codigo: "limite_plan"` y un
  mensaje listo para mostrar. Las consultas de DNI/RUC responden 422 en `numero`,
  como el resto de fallas de esa consulta.
- Una función que el plan no trae responde 403 con `codigo: "plan_sin_funcion"`
  (estado de cuenta y anticipos). Los permisos de compras, proveedores y cuentas
  por pagar se quitan de `permisos`, así que la app ya no los muestra.
- Cuentan los comprobantes nuevos (boletas y facturas) en producción: no las
  pruebas (beta) ni las notas de crédito o débito, para no bloquear una corrección.
  Las notas de venta no se limitan. Los topes de mes se renuevan el día 1.
- Las consultas de DNI/RUC cuentan solo cuando se pide a apisperu: un número ya
  guardado en caché no gasta.
- `GET auth/me` y el ingreso traen `funciones` (`compras`, `credito`) del plan.
- `GET plan` (cualquier usuario de una bodega) responde `codigo`, `nombre`,
  `precio`, `funciones`, `limites` y `uso`. El detalle de una bodega en el panel
  (`GET admin/empresas/{id}`) trae `uso_plan` con lo mismo.

## 22. Qué compró un cliente

`GET ventas/de-cliente/{id}?fecha=2026-12-10` (permiso `ventas.ver`) responde igual que
`GET ventas`, pero solo con las ventas de ese cliente en ese día: `data` con sus líneas
y `resumen` con `cantidad` y `total` (lo anulado se lista y no se suma). Solo salen las
ventas en las que se eligió al cliente.
