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
      AccionModulo('Ver resumen', Icons.insights_outlined, _consultar),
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
        permiso: 'proveedores.crear',
      ),
      AccionModulo('Ver resumen', Icons.insights_outlined, _consultar),
    ],
  ),
  AppModulo(
    slug: 'almacen',
    titulo: 'Almacén',
    icono: Icons.warehouse_outlined,
    iconoActivo: Icons.warehouse,
    acciones: [
      AccionModulo(
        'Ingresar stock',
        Icons.add_box,
        _crear,
        permiso: 'compras.crear',
      ),
      AccionModulo(
        'Escanear código',
        Icons.qr_code_scanner,
        _consultar,
        permiso: 'almacen.ajustar',
      ),
      AccionModulo('Ver resumen', Icons.insights_outlined, _consultar),
    ],
  ),
  AppModulo(
    slug: 'recepcion-de-compras',
    titulo: 'Recepción de compras',
    corto: 'Recepción',
    permiso: 'compras.ver',
    icono: Icons.move_to_inbox_outlined,
    iconoActivo: Icons.move_to_inbox,
    acciones: [
      AccionModulo(
        'Registrar compra',
        Icons.add_shopping_cart,
        _crear,
        permiso: 'compras.crear',
      ),
    ],
  ),
  AppModulo(
    slug: 'kardex',
    titulo: 'Kardex',
    icono: Icons.sync_alt_outlined,
    iconoActivo: Icons.sync_alt,
    acciones: [],
  ),
  AppModulo(
    slug: 'lista-de-precios',
    titulo: 'Lista de precios',
    corto: 'Precios',
    icono: Icons.sell_outlined,
    iconoActivo: Icons.sell,
    acciones: [],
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
    slug: 'comprobantes',
    titulo: 'Comprobantes',
    corto: 'Boletas',
    icono: Icons.receipt_long_outlined,
    iconoActivo: Icons.receipt_long,
    acciones: [],
  ),
  AppModulo(
    slug: 'cuentas-por-cobrar',
    titulo: 'Cuentas por cobrar',
    corto: 'Cobrar',
    icono: Icons.request_quote_outlined,
    iconoActivo: Icons.request_quote,
    acciones: [
      AccionModulo(
        'Recibir anticipo',
        Icons.savings,
        _crear,
        permiso: 'cuentas-por-cobrar.cobrar',
        funcion: 'credito',
      ),
      AccionModulo(
        'Registrar cobro',
        Icons.payments,
        _crear,
        permiso: 'cuentas-por-cobrar.cobrar',
      ),
      AccionModulo('Ver resumen', Icons.insights_outlined, _consultar),
    ],
  ),
  AppModulo(
    slug: 'cuentas-por-pagar',
    titulo: 'Cuentas por pagar',
    corto: 'Pagar',
    icono: Icons.money_off_outlined,
    iconoActivo: Icons.money_off,
    acciones: [
      AccionModulo(
        'Registrar pago',
        Icons.payments,
        _crear,
        permiso: 'cuentas-por-pagar.pagar',
      ),
      AccionModulo(
        'Nueva deuda',
        Icons.note_add,
        _mover,
        permiso: 'cuentas-por-pagar.pagar',
      ),
      AccionModulo('Ver resumen', Icons.insights_outlined, _consultar),
    ],
  ),
  AppModulo(
    slug: 'estado-de-cuenta',
    titulo: 'Estado de cuenta',
    corto: 'Estados',
    icono: Icons.account_balance_wallet_outlined,
    iconoActivo: Icons.account_balance_wallet,
    // Lo ve quien ve las cuentas por cobrar.
    permiso: 'cuentas-por-cobrar.ver',
    funcion: 'credito',
    acciones: [
      AccionModulo(
        'Recibir anticipo',
        Icons.savings,
        _crear,
        permiso: 'cuentas-por-cobrar.cobrar',
        funcion: 'credito',
      ),
      AccionModulo(
        'Línea de crédito',
        Icons.speed,
        _crear,
        permiso: 'cuentas-por-cobrar.credito',
        funcion: 'credito',
      ),
    ],
  ),
  AppModulo(
    slug: 'ganancias',
    titulo: 'Ganancias',
    icono: Icons.trending_up_outlined,
    iconoActivo: Icons.trending_up,
    acciones: [],
  ),
  AppModulo(
    slug: 'clientes',
    titulo: 'Clientes',
    icono: Icons.people_alt_outlined,
    iconoActivo: Icons.people_alt,
    acciones: [
      AccionModulo(
        'Nuevo cliente',
        Icons.person_add,
        _crear,
        permiso: 'clientes.crear',
      ),
      AccionModulo(
        'Recibir anticipo',
        Icons.savings,
        _crear,
        permiso: 'cuentas-por-cobrar.cobrar',
        funcion: 'credito',
      ),
      AccionModulo(
        'Línea de crédito',
        Icons.speed,
        _crear,
        permiso: 'cuentas-por-cobrar.credito',
        funcion: 'credito',
      ),
    ],
  ),
  AppModulo(
    slug: 'proveedores',
    titulo: 'Proveedores',
    icono: Icons.local_shipping_outlined,
    iconoActivo: Icons.local_shipping,
    acciones: [
      AccionModulo(
        'Nuevo proveedor',
        Icons.add_business,
        _crear,
        permiso: 'proveedores.crear',
      ),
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
        'Categorías y marcas',
        Icons.account_tree_outlined,
        _mover,
        permiso: 'productos.editar',
      ),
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
