import 'package:flutter/material.dart';

import 'app_modulo.dart';

// Colores de las acciones: el mismo significado en todos los módulos.
const _crear = Color(0xFF16A34A); // nuevo, ingreso
const _consultar = Color(0xFF0E90C7); // buscar, escanear
const _mover = Color(0xFF7C3AED); // transferir, ajustar, importar
const _salida = Color(0xFFD97706); // egreso, cierre, recordatorio
const _documento = Color(0xFFDC2626); // PDF, anulaciones

/// Los módulos en el orden en que aparecen. Para agregar, quitar o reordenar
/// alcanza con editar esta lista: la barra y "Más" se arman solas.
const modulosApp = <AppModulo>[
  AppModulo(
    slug: 'dashboard',
    titulo: 'Dashboard',
    corto: 'Inicio',
    icono: Icons.dashboard_outlined,
    iconoActivo: Icons.dashboard,
    // Atajos a lo que más se usa.
    acciones: [
      AccionModulo(
        'Nueva nota de venta',
        Icons.sticky_note_2,
        _crear,
        permiso: 'ventas.crear',
      ),
      AccionModulo(
        'Nueva boleta',
        Icons.receipt_long,
        _consultar,
        permiso: 'comprobantes.emitir',
      ),
      AccionModulo(
        'Registrar compra',
        Icons.add_shopping_cart,
        _mover,
        permiso: 'compras.crear',
      ),
      AccionModulo(
        'Nuevo producto',
        Icons.add,
        _salida,
        permiso: 'productos.crear',
      ),
    ],
  ),
  AppModulo(
    slug: 'ventas',
    titulo: 'Ventas',
    icono: Icons.point_of_sale_outlined,
    iconoActivo: Icons.point_of_sale,
    acciones: [
      // Venta interna: no se envía a SUNAT.
      AccionModulo(
        'Nueva nota de venta',
        Icons.sticky_note_2,
        _crear,
        permiso: 'ventas.crear',
      ),
      AccionModulo(
        'Nueva boleta',
        Icons.receipt_long,
        _crear,
        permiso: 'comprobantes.emitir',
      ),
      AccionModulo(
        'Nueva factura',
        Icons.description,
        _crear,
        permiso: 'comprobantes.emitir',
      ),
      AccionModulo(
        'Escanear producto',
        Icons.qr_code_scanner,
        _consultar,
        permiso: 'ventas.crear',
      ),
      AccionModulo(
        'Nota de crédito',
        Icons.remove_circle_outline,
        _documento,
        permiso: 'comprobantes.emitir',
      ),
      AccionModulo(
        'Nota de débito',
        Icons.add_circle_outline,
        _salida,
        permiso: 'comprobantes.emitir',
      ),
    ],
  ),
  AppModulo(
    slug: 'compras',
    titulo: 'Compras',
    icono: Icons.shopping_cart_outlined,
    iconoActivo: Icons.shopping_cart,
    acciones: [
      AccionModulo(
        'Registrar compra',
        Icons.add_shopping_cart,
        _crear,
        permiso: 'compras.crear',
      ),
      AccionModulo(
        'Escanear producto',
        Icons.qr_code_scanner,
        _consultar,
        permiso: 'compras.crear',
      ),
      AccionModulo(
        'Nuevo proveedor',
        Icons.add_business,
        _mover,
        permiso: 'proveedores.ver',
      ),
      AccionModulo('Exportar PDF', Icons.picture_as_pdf, _documento),
    ],
  ),
  AppModulo(
    slug: 'almacen',
    titulo: 'Almacén',
    icono: Icons.warehouse_outlined,
    iconoActivo: Icons.warehouse,
    acciones: [
      AccionModulo('Ingresar stock', Icons.add_box, _crear),
      AccionModulo('Transferir', Icons.swap_horiz, _mover),
      AccionModulo('Ajustar stock', Icons.tune, _salida),
      AccionModulo('Escanear código', Icons.qr_code_scanner, _consultar),
    ],
  ),
  AppModulo(
    slug: 'kardex',
    titulo: 'Kardex',
    icono: Icons.sync_alt_outlined,
    iconoActivo: Icons.sync_alt,
    acciones: [
      AccionModulo('Buscar producto', Icons.search, _consultar),
      AccionModulo('Filtrar fechas', Icons.date_range, _mover),
      AccionModulo('Exportar PDF', Icons.picture_as_pdf, _documento),
      AccionModulo('Exportar Excel', Icons.table_view, _crear),
    ],
  ),
  AppModulo(
    slug: 'lista-de-precios',
    titulo: 'Lista de precios',
    corto: 'Precios',
    icono: Icons.sell_outlined,
    iconoActivo: Icons.sell,
    acciones: [
      AccionModulo('Nueva lista', Icons.playlist_add, _crear),
      AccionModulo('Actualizar precios', Icons.price_change, _mover),
      AccionModulo('Compartir', Icons.share, _consultar),
      AccionModulo('Exportar PDF', Icons.picture_as_pdf, _documento),
    ],
  ),
  AppModulo(
    slug: 'caja',
    titulo: 'Caja',
    icono: Icons.account_balance_wallet_outlined,
    iconoActivo: Icons.account_balance_wallet,
    acciones: [
      AccionModulo(
        'Abrir caja',
        Icons.lock_open,
        _crear,
        permiso: 'caja.abrir',
      ),
      AccionModulo(
        'Registrar ingreso',
        Icons.south_west,
        _consultar,
        permiso: 'caja.movimientos',
      ),
      AccionModulo(
        'Registrar egreso',
        Icons.north_east,
        _salida,
        permiso: 'caja.movimientos',
      ),
      AccionModulo(
        'Cerrar caja',
        Icons.lock,
        _documento,
        permiso: 'caja.abrir',
      ),
    ],
  ),
  AppModulo(
    slug: 'metodos-de-pago',
    titulo: 'Métodos de pago',
    corto: 'Pagos',
    icono: Icons.credit_card_outlined,
    iconoActivo: Icons.credit_card,
    acciones: [
      AccionModulo(
        'Nuevo método',
        Icons.add_card,
        _crear,
        permiso: 'metodos-de-pago.crear',
      ),
    ],
  ),
  AppModulo(
    slug: 'cuentas-por-cobrar',
    titulo: 'Cuentas por cobrar',
    corto: 'Cobrar',
    icono: Icons.request_quote_outlined,
    iconoActivo: Icons.request_quote,
    acciones: [
      AccionModulo('Registrar cobro', Icons.payments, _crear),
      AccionModulo('Estado de cuenta', Icons.summarize, _consultar),
      AccionModulo('Enviar recordatorio', Icons.send, _salida),
      AccionModulo('Exportar PDF', Icons.picture_as_pdf, _documento),
    ],
  ),
  AppModulo(
    slug: 'cuentas-por-pagar',
    titulo: 'Cuentas por pagar',
    corto: 'Pagar',
    icono: Icons.money_off_outlined,
    iconoActivo: Icons.money_off,
    acciones: [
      AccionModulo('Registrar pago', Icons.payments, _crear),
      AccionModulo('Nueva deuda', Icons.note_add, _mover),
      AccionModulo('Estado de cuenta', Icons.summarize, _consultar),
      AccionModulo('Exportar PDF', Icons.picture_as_pdf, _documento),
    ],
  ),
  AppModulo(
    slug: 'ganancias',
    titulo: 'Ganancias',
    icono: Icons.trending_up_outlined,
    iconoActivo: Icons.trending_up,
    acciones: [
      AccionModulo('Filtrar fechas', Icons.date_range, _mover),
      AccionModulo('Ver por producto', Icons.bar_chart, _consultar),
      AccionModulo('Exportar PDF', Icons.picture_as_pdf, _documento),
      AccionModulo('Exportar Excel', Icons.table_view, _crear),
    ],
  ),
  AppModulo(
    slug: 'clientes',
    titulo: 'Clientes',
    icono: Icons.people_alt_outlined,
    iconoActivo: Icons.people_alt,
    acciones: [
      AccionModulo('Nuevo cliente', Icons.person_add, _crear),
      AccionModulo('Buscar por DNI o RUC', Icons.search, _consultar),
      AccionModulo('Importar', Icons.upload_file, _mover),
      AccionModulo('Exportar', Icons.download, _salida),
    ],
  ),
  AppModulo(
    slug: 'proveedores',
    titulo: 'Proveedores',
    icono: Icons.local_shipping_outlined,
    iconoActivo: Icons.local_shipping,
    acciones: [
      AccionModulo('Nuevo proveedor', Icons.add_business, _crear),
      AccionModulo('Buscar por RUC', Icons.search, _consultar),
      AccionModulo('Importar', Icons.upload_file, _mover),
      AccionModulo('Exportar', Icons.download, _salida),
    ],
  ),
  AppModulo(
    slug: 'productos',
    titulo: 'Productos',
    icono: Icons.category_outlined,
    iconoActivo: Icons.category,
    acciones: [
      AccionModulo(
        'Nuevo producto',
        Icons.add,
        _crear,
        permiso: 'productos.crear',
      ),
      AccionModulo('Escanear código', Icons.qr_code_scanner, _consultar),
      AccionModulo(
        'Importar',
        Icons.upload_file,
        _mover,
        permiso: 'productos.crear',
      ),
      AccionModulo('Exportar', Icons.download, _salida),
    ],
  ),
  AppModulo(
    slug: 'facturacion',
    titulo: 'Facturación SUNAT',
    corto: 'SUNAT',
    icono: Icons.verified_outlined,
    iconoActivo: Icons.verified,
    acceso: AccesoModulo.soloDueno,
    acciones: [],
  ),
  AppModulo(
    slug: 'usuarios',
    titulo: 'Usuarios',
    icono: Icons.manage_accounts_outlined,
    iconoActivo: Icons.manage_accounts,
    acceso: AccesoModulo.soloDueno,
    acciones: [AccionModulo('Nuevo usuario', Icons.person_add, _crear)],
  ),
  AppModulo(
    slug: 'roles',
    titulo: 'Roles y accesos',
    corto: 'Roles',
    icono: Icons.admin_panel_settings_outlined,
    iconoActivo: Icons.admin_panel_settings,
    acceso: AccesoModulo.soloDueno,
    acciones: [AccionModulo('Nuevo rol', Icons.add_moderator, _crear)],
  ),
  AppModulo(
    slug: 'perfil',
    titulo: 'Perfil',
    icono: Icons.account_circle_outlined,
    iconoActivo: Icons.account_circle,
    acceso: AccesoModulo.todos,
    acciones: [],
  ),
];
