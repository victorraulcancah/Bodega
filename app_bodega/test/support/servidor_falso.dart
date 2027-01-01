import 'dart:convert';

import 'package:app_bodega/core/network/api_client.dart';
import 'package:app_bodega/core/security/huella.dart';
import 'package:app_bodega/core/storage/almacen.dart';
import 'package:app_bodega/data/api/consulta_api.dart';
import 'package:app_bodega/data/api/sesion_api.dart';
import 'package:app_bodega/data/repositorios.dart';
import 'package:app_bodega/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:app_bodega/presentation/widgets/menu_lateral.dart';

const direccion = 'http://prueba/api';

/// Todos los permisos, como los de config/permisos.php.
const todos = {
  'dashboard.ver', 'ventas.ver', 'ventas.crear', 'ventas.rebajar',
  'compras.ver', 'compras.crear', 'almacen.ver', 'kardex.ver',
  'caja.abrir', 'caja.movimientos', 'metodos-de-pago.ver',
  'metodos-de-pago.crear',
  'lista-de-precios.ver', 'caja.ver', 'cuentas-por-cobrar.ver',
  'cuentas-por-pagar.ver', 'ganancias.ver', 'clientes.ver',
  'proveedores.ver', 'productos.ver', 'productos.crear', 'comprobantes.ver',
  'comprobantes.emitir', 'ventas.anular', 'compras.anular', 'productos.editar',
  'almacen.ajustar', 'lista-de-precios.editar', 'clientes.crear',
  'proveedores.crear',
  'cuentas-por-cobrar.cobrar',
  'cuentas-por-cobrar.credito',
  'cuentas-por-pagar.pagar', 'ventas.editar', 'ventas.descontar', //
};

/// Los de un vendedor sin rol propio.
const deVendedor = {
  'dashboard.ver', 'ventas.ver', 'ventas.crear', 'productos.ver',
  'comprobantes.ver', 'comprobantes.emitir', //
};

class AlmacenEnMemoria implements Almacen {
  final valores = <String, String>{};

  @override
  Future<String?> leer(String clave) async => valores[clave];

  @override
  Future<void> guardar(String clave, String? valor) async {
    valor == null ? valores.remove(clave) : valores[clave] = valor;
  }
}

class Pedido {
  final String metodo;
  final String ruta;
  final Map<String, String> consulta;
  final Json? cuerpo;
  final String? token;

  Pedido(this.metodo, this.ruta, this.consulta, this.cuerpo, this.token);

  @override
  String toString() => '$metodo $ruta';
}

http.Response json(Object cuerpo, [int estado = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(cuerpo)),
  estado,
  headers: {'content-type': 'application/json'},
);

http.Response invalido(String campo, String mensaje) => json({
  'message': mensaje,
  'errors': {
    campo: [mensaje],
  },
}, 422);

Json _presentacion(
  int id,
  String nombre,
  num factor,
  num precio, {
  bool compra = false,
  String? codigo,
}) => {
  'id': id,
  'nombre': nombre,
  'codigo_sunat': 'NIU',
  'factor': factor,
  'se_compra': compra,
  'se_vende': true,
  'precio_venta': precio,
  'codigo_barras': codigo,
};

Json _producto(
  int id,
  String nombre,
  String unidad,
  num stock,
  num costo,
  List<Json> presentaciones, {
  String? marca,
}) => {
  'id': id,
  'nombre': nombre,
  'unidad_base': unidad,
  'stock': stock,
  'costo_promedio': costo,
  'categoria': {'id': 1, 'nombre': 'Abarrotes'},
  'subcategoria': null,
  'marca': marca == null ? null : {'id': 2, 'nombre': marca},
  'submarca': null,
  'presentaciones': presentaciones,
};

Json _medio(int id, String nombre, String tipo, {String? detalle}) => {
  'id': id,
  'nombre': nombre,
  'tipo': tipo,
  'detalle': detalle,
  'activo': true,
};

Json _contacto(int id, String nombre, {String? documento}) => {
  'id': id,
  'nombre': nombre,
  'documento': documento,
  'telefono': null,
  'direccion': null,
};

Json _movimiento(
  int id,
  String tipo,
  String producto,
  String presentacion,
  num importe,
) => {
  'id': id,
  'tipo': tipo,
  'fecha': '2026-11-28 09:00:00',
  'producto': producto,
  'unidad_base': 'kilogramo',
  'presentacion': presentacion,
  'cantidad': 1,
  'unidades_base': 50,
  'importe': importe,
  'ganancia': null,
  'stock_resultante': 137.5,
  'suelto': false,
};

Json _cuentas(int contacto, String nombre, String concepto, num saldo) => {
  'total': saldo,
  'cuentas': [
    <String, dynamic>{
      'contacto': {'id': contacto, 'nombre': nombre, 'telefono': null},
      'saldo': saldo,
      'documentos': [
        <String, dynamic>{
          'id': 9,
          'concepto': concepto,
          'fecha': '2026-11-20 09:00:00',
          'vence': null,
          'manual': false,
          'total': saldo,
          'saldo': saldo,
          'abonos': <Json>[],
        },
      ],
    },
  ],
};

/// Un fiado que se terminó de cobrar con Yape.
Json _pagada() {
  final json = _cuentas(1, 'Rosa Quispe', 'NV-000008', 20);
  final persona = (json['cuentas'] as List).first as Json..['saldo'] = 0;
  (persona['documentos'] as List).first as Json
    ..['saldo'] = 0
    ..['abonos'] = <Json>[
      {
        'id': 4,
        'monto': 20,
        'medio': 'Yape',
        'medio_pago_id': 2,
        'fecha': '2026-11-27 12:00:00',
        'en_efectivo': false,
        'del_turno': true,
      },
    ];
  return json;
}

Json _comprobante(
  int id,
  String tipo,
  String numero,
  String estado, {
  int? venta,
}) => {
  'id': id,
  'venta_id': venta,
  'tipo': tipo,
  'numero_completo': numero,
  'fecha_emision': '2026-11-28 10:00:00',
  'cliente': {'num_doc': '00000000', 'nombre': 'CLIENTES VARIOS'},
  'totales': {
    'gravadas': 28.81,
    'exoneradas': 4.2,
    'inafectas': 0,
    'igv': 5.19,
    'total': 38.2,
  },
  'detalles': [
    {'descripcion': 'Arroz a granel', 'cantidad': 1, 'total': 38.2},
  ],
  'afectado': null,
  'sunat': {'estado': estado, 'mensaje': null},
};

/// Imita la API con lo justo: guarda lo que la app envía y responde como el
/// backend. Las reglas de verdad se prueban allá.
class ServidorFalso {
  ServidorFalso({this.rol = 'dueno', Set<String>? permisos, this.funciones})
    : permisos = permisos ?? (rol == 'dueno' ? todos : deVendedor);

  /// Lo que trae el plan de la bodega; null: todo.
  List<String>? funciones;

  String rol;
  Set<String> permisos;
  final pedidos = <Pedido>[];

  /// Respuestas que una prueba quiere cambiar, por "METODO ruta".
  final respuestas = <String, http.Response Function(Pedido)>{};

  final ventas = <Json>[];

  final medios = <Json>[
    _medio(1, 'Efectivo', 'efectivo'),
    _medio(2, 'Yape', 'digital', detalle: 'Yape 999 888 777'),
    _medio(3, 'Fiado', 'credito'),
  ];

  /// Por qué la bodega no puede emitir; null: ya puede.
  String? sinFacturacion;

  /// Lo que responde SUNAT al emitir.
  String estadoSunat = 'aceptado';

  /// Los datos de SUNAT guardados; null: sin configurar.
  Json? configuracion;

  final series = <Json>[
    {'tipo': 'boleta', 'serie': 'B001', 'ultimo_numero': 0},
    {'tipo': 'factura', 'serie': 'F001', 'ultimo_numero': 0},
  ];

  int _emitidos = 0;

  Json _emitir(Json pedido) => {
    'id': ++_emitidos,
    'tipo': pedido['tipo'],
    'numero_completo':
        '${pedido['tipo'] == 'factura' ? 'F' : 'B'}001-$_emitidos',
    'estado': estadoSunat,
    'mensaje': estadoSunat == 'aceptado' ? null : 'Sin conexión con SUNAT.',
  };

  final contactos = <String, List<Json>>{
    'clientes': [_contacto(1, 'Rosa Quispe', documento: '45678912')],
    'proveedores': [
      _contacto(2, 'Distribuidora Sur', documento: '20111111111'),
    ],
  };

  final compras = <Json>[
    {
      'id': 1,
      'fecha': '2026-11-28 09:00:00',
      'total': 185,
      'proveedor': 'Distribuidora Sur',
      'deuda': {'monto': 185, 'pagado': 0, 'vence': '2026-12-13'},
      'anulada': null,
      'lineas': [_movimiento(1, 'compra', 'Arroz a granel', 'Saco 50 kg', 185)],
    },
  ];

  /// Lo que se debe, por ruta.
  final cuentas = <String, Json>{
    'cuentas-por-cobrar': _cuentas(1, 'Rosa Quispe', 'NV-000009', 30),
    'cuentas-por-pagar': _cuentas(2, 'Distribuidora Sur', 'Compra', 185),
  };

  /// Si las ventas que se corrigen son del turno de caja abierto.
  bool delTurno = true;

  /// Lo que ya se terminó de pagar.
  final pagadas = <String, Json>{
    'cuentas-por-cobrar': _pagada(),
    'cuentas-por-pagar': {'total': 0, 'cuentas': <Json>[]},
  };

  /// Los de la lista de comprobantes, por id.
  final comprobantes = <int, Json>{
    7: _comprobante(7, 'boleta', 'B001-7', 'aceptado', venta: 4),
    3: _comprobante(3, 'factura', 'F001-3', 'error'),
  };

  /// Cómo escuchar en vivo; null: sin tiempo real.
  Json? tiempoReal;

  /// El turno abierto; null con la caja cerrada.
  Json? caja;
  final cierres = <Json>[];
  final roles = <Json>[
    {
      'id': 7,
      'nombre': 'Cajero',
      'permisos': ['ventas.ver', 'ventas.crear'],
      'usuarios': 0,
    },
  ];

  final productos = <Json>[
    _producto(1, 'Arroz a granel', 'kilogramo', 137.5, 3.3, [
      _presentacion(11, '¼ kg', 0.25, 1.2),
      _presentacion(12, 'Kilo', 1, 4.2),
      _presentacion(13, 'Saco 50 kg', 50, 185, compra: true),
    ]),
    _producto(2, 'Arroz bolsa 5 kg', 'unidad', 37, 22, [
      _presentacion(21, 'Unidad', 1, 24.9, codigo: '7750000000014'),
      _presentacion(
        22,
        'Fardo x 10',
        10,
        235,
        compra: true,
        codigo: '7750000000021',
      ),
    ], marca: 'Costeño'),
  ];

  List<Pedido> hechos(String metodo, String ruta) => [
    for (final p in pedidos)
      if (p.metodo == metodo && p.ruta == ruta) p,
  ];

  Json get usuario => {
    'id': rol == 'dueno' ? 1 : 2,
    'name': 'Ana Prueba',
    'email': 'ana@bodega.test',
    'rol': rol,
    'rol_nombre': rol == 'dueno' ? 'Dueño' : 'Vendedor',
    'permisos': rol == 'superadmin' ? <String>[] : permisos.toList(),
    if (funciones != null) 'funciones': funciones,
    'empresa': rol == 'superadmin'
        ? null
        : {
            'nombre': 'Bodega de prueba',
            'vence_el': '2027-11-28',
            'situacion': 'vigente',
            'dias_restantes': 365,
          },
  };

  late final cliente = MockClient((peticion) async {
    final ruta = peticion.url.path.replaceFirst('/api/', '');
    final adjunta =
        peticion.headers['content-type']?.startsWith('multipart') ?? false;
    final pedido = Pedido(
      peticion.method,
      ruta,
      peticion.url.queryParameters,
      peticion.body.isEmpty
          ? null
          // Un formulario con archivos se revisa como texto.
          : adjunta
          ? {'formulario': peticion.body}
          : jsonDecode(peticion.body) as Json,
      peticion.headers['Authorization']?.replaceFirst('Bearer ', ''),
    );
    pedidos.add(pedido);

    // Como el servidor: estas listas no dan más de 100 por página.
    final porPagina = int.tryParse(pedido.consulta['por_pagina'] ?? '');
    if (porPagina != null &&
        porPagina > 100 &&
        const ['ventas', 'compras', 'comprobantes', 'cajas'].contains(ruta)) {
      return json({
        'message': 'El campo por pagina debe estar entre 1 y 100.',
      }, 422);
    }

    final propia = respuestas['${pedido.metodo} $ruta'];
    return propia != null ? propia(pedido) : _responder(pedido);
  });

  Json _buscar(int presentacion) => productos.firstWhere(
    (p) => (p['presentaciones'] as List).any((x) => x['id'] == presentacion),
  );

  /// Lo rebajado y lo regalado en el último cálculo.
  double _rebajado = 0;
  double _regalado = 0;

  /// Cuánto se rebaja de [valor] según un descuento pedido.
  double _rebaja(double valor, Json? descuento) {
    if (descuento == null) return 0;
    final pedido = (descuento['valor'] as num).toDouble();
    return descuento['tipo'] == 'porcentaje' ? valor * pedido / 100 : pedido;
  }

  /// Lo que costaría cada línea, o el error de stock.
  ({List<Json> lineas, double total, String? error}) _calcular(Json cuerpo) {
    final lineas = <Json>[];
    var total = 0.0;
    _rebajado = 0;
    _regalado = 0;

    for (final linea in (cuerpo['lineas'] as List).cast<Json>()) {
      final suelto = linea['suelto'] as Json?;
      final producto = suelto != null
          ? productos.firstWhere((p) => p['id'] == linea['producto_id'])
          : _buscar(linea['presentacion_id'] as int);
      final presentaciones = (producto['presentaciones'] as List).cast<Json>();

      late final double unidades, importe;
      late final String nombre;
      String? regla;
      if (suelto != null) {
        final valor = (suelto['valor'] as num).toDouble();
        unidades = switch (suelto['modo']) {
          'chica' => valor / 1000,
          'monto' => 0.476,
          _ => valor,
        };
        importe = switch (suelto['modo']) {
          'monto' => valor,
          _ when unidades == 0.25 => 1.2,
          _ => (unidades * 42).floor() / 10,
        };
        regla = unidades == 0.25 ? 'precio de ¼ kg' : 'proporcional';
        nombre = 'Kilo';
      } else {
        final presentacion = presentaciones.firstWhere(
          (x) => x['id'] == linea['presentacion_id'],
        );
        final cantidad = (linea['cantidad'] as num).toDouble();
        final precio =
            (linea['costo_unitario'] ??
                    linea['precio'] ??
                    presentacion['precio_venta'])
                as num;
        unidades = cantidad * (presentacion['factor'] as num);
        importe =
            (linea['costo_total'] as num?)?.toDouble() ?? cantidad * precio;
        nombre = presentacion['nombre'] as String;
      }

      final compra =
          linea.containsKey('costo_unitario') ||
          linea.containsKey('costo_total');
      final stock =
          (producto['stock'] as num) + (compra ? unidades : -unidades);
      if (stock < 0) {
        return (
          lineas: lineas,
          total: total,
          error: '${producto['nombre']}: No alcanza el stock.',
        );
      }
      final regalo = linea['regalo'] == true;
      final rebaja = regalo
          ? importe
          : _rebaja(importe, linea['descuento'] as Json?);
      regalo ? _regalado += rebaja : _rebajado += rebaja;
      total += importe - rebaja;
      lineas.add({
        'descuento': rebaja,
        'regalo': regalo,
        'presentacion_id': suelto != null ? 12 : linea['presentacion_id'],
        'producto_id': producto['id'],
        'producto': producto['nombre'],
        'unidad_base': producto['unidad_base'],
        'presentacion': nombre,
        'cantidad': suelto != null ? unidades : linea['cantidad'],
        'unidades_base': unidades,
        'importe': importe - rebaja,
        'ganancia': 1,
        'stock_resultante': stock,
        'costo_promedio': producto['costo_promedio'],
        'suelto': suelto != null,
        'regla': regla,
      });
    }
    return (
      lineas: lineas,
      total: double.parse(total.toStringAsFixed(2)),
      error: null,
    );
  }

  /// Cómo quedaría una venta corregida.
  ({List<Json> lineas, double total, String? error}) _corregir(
    Json venta,
    Json cuerpo,
  ) {
    final lineas = <Json>[];

    for (final linea in (cuerpo['lineas'] as List).cast<Json>()) {
      if (linea['linea_id'] != null) {
        final antes = (venta['lineas'] as List).cast<Json>().firstWhere(
          (l) => l['id'] == linea['linea_id'],
        );
        final cantidad =
            (linea['cantidad'] as num?) ?? antes['cantidad'] as num;
        final precio = (antes['importe'] as num) / (antes['cantidad'] as num);
        lineas.add({
          ...antes,
          'cantidad': cantidad,
          'importe': antes['suelto'] == true
              ? antes['importe']
              : cantidad * precio,
          'stock_resultante': 1,
        });
      } else {
        final c = _calcular({
          'lineas': [linea],
        });
        if (c.error != null) return c;
        lineas.add({
          ...c.lineas.single,
          'id': 100 + lineas.length,
          'tipo': 'venta',
          'fecha': '2026-11-28 12:00:00',
        });
      }
    }
    return (
      lineas: lineas,
      total: lineas.fold<double>(0, (s, l) => s + (l['importe'] as num)),
      error: null,
    );
  }

  /// Lo que la cuenta del cliente 1 tiene a favor y su tope.
  double aFavor = 0;
  double? limite;

  http.Response _estadoDeCuenta() => json({
    'data': {
      'cliente': {'id': 1, 'nombre': 'Rosa Quispe', 'limite_credito': limite},
      'deuda': 0,
      'a_favor': aFavor,
      'disponible': limite == null ? null : limite! + aFavor,
      'movimientos': [
        if (aFavor > 0)
          {
            'fecha': '2026-11-28 10:00:00',
            'concepto': 'Anticipo (Efectivo)',
            'cargo': 0,
            'abono': aFavor,
            'saldo': -aFavor,
          },
      ],
    },
  });

  /// Compras, cuentas, contactos, almacén y reportes. null: no es de aquí.
  http.Response? _gestion(Pedido p) {
    final ruta = p.ruta;
    if (ruta.startsWith('clientes/1/')) {
      if (ruta.endsWith('anticipos')) {
        aFavor += (p.cuerpo!['monto'] as num).toDouble();
      }
      if (ruta.endsWith('linea-de-credito')) {
        limite = (p.cuerpo!['limite_credito'] as num?)?.toDouble();
      }
      return _estadoDeCuenta();
    }
    int numero(int parte) => int.parse(ruta.split('/')[parte]);
    final anulada = {
      'fecha': '2026-11-28 11:00:00',
      'motivo': p.cuerpo?['motivo'],
      'por': 'Ana Prueba',
    };

    switch ('${p.metodo} $ruta') {
      case 'GET reportes/dashboard':
        num? si(String permiso, num valor) =>
            permisos.contains(permiso) ? valor : null;
        final vendido = ventas.fold<num>(0, (s, v) => s + (v['total'] as num));
        return json({
          'data': {
            'ventas_hoy': si('ventas.ver', vendido),
            'ganancia_hoy': si('ganancias.ver', ventas.length),
            'compras_hoy': si('compras.ver', 185),
            'en_caja': permisos.contains('caja.ver')
                ? (caja?['esperado'])
                : null,
            'por_cobrar': si('cuentas-por-cobrar.ver', 30),
            'por_pagar': si('cuentas-por-pagar.ver', 185),
            'semana': [
              for (var dia = 22; dia <= 28; dia++)
                {'fecha': '2026-11-$dia', 'total': dia == 28 ? vendido : 0},
            ],
            'mas_vendidos': <Json>[],
          },
        });
      case 'GET reportes/ganancias':
        return json({
          'data': {
            'cantidad': 3,
            'total': 147.6,
            'costo': 122.39,
            'ganancia': 25.21,
            'por_dia': [
              {'fecha': '2026-11-28', 'total': 147.6, 'ganancia': 25.21},
            ],
            'por_producto': [
              {
                'producto': 'Arroz a granel',
                'unidad_base': 'kilogramo',
                'unidades': 12.5,
                'importe': 52.5,
                'ganancia': 11.25,
              },
            ],
          },
        });
      case 'GET comprobantes':
        return json({
          'data': [
            for (final c in comprobantes.values)
              if (p.consulta['tipo'] == null || c['tipo'] == p.consulta['tipo'])
                c,
          ],
        });
      case 'POST notas':
        comprobantes[8] = _comprobante(8, 'nota_debito', 'BD01-1', 'aceptado');
        return json({'data': comprobantes[8]}, 201);
      case 'GET tiempo-real':
        return json({'data': tiempoReal});
      case 'GET almacen/resumen':
        return json({
          'data': {'productos': 2, 'sin_stock': 0, 'valor': 1267.75},
        });
      case 'GET movimientos':
        return json({
          'data': [
            _movimiento(2, 'ajuste', 'Arroz a granel', 'Kilo', 6.6)
              ..['unidades_base'] = -2
              ..['motivo'] = 'Se malogró',
          ],
        });
      case 'GET compras':
        return json({
          'data': p.consulta['por_recibir'] == '1'
              ? [
                  for (final c in compras)
                    if (c['por_recibir'] != null) c,
                ]
              : compras,
        });
      case 'GET cuentas-por-cobrar' || 'GET cuentas-por-pagar':
        return json({
          'data': p.consulta['estado'] == 'pagadas'
              ? pagadas[ruta]
              : cuentas[ruta],
        });
      case 'POST cuentas-por-cobrar/cobros' || 'POST cuentas-por-pagar/pagos':
        final cual = ruta.substring(0, ruta.lastIndexOf('/'));
        final persona = (cuentas[cual]!['cuentas'] as List).first as Json;
        final documento = (persona['documentos'] as List).first as Json;
        final monto = p.cuerpo!['monto'] as num;
        for (final fila in [cuentas[cual]!, persona, documento]) {
          final campo = fila.containsKey('total') && fila.containsKey('cuentas')
              ? 'total'
              : 'saldo';
          fila[campo] = (fila[campo] as num) - monto;
        }
        (documento['abonos'] as List).add(<String, dynamic>{
          'id': 5,
          'monto': monto,
          'medio': 'Efectivo',
          'fecha': '2026-11-28 12:00:00',
        });
        return json({'data': cuentas[cual]});
      case 'POST cuentas-por-pagar/deudas':
        return json({'data': cuentas['cuentas-por-pagar']}, 201);
    }

    final venta = RegExp(r'^ventas/(\d+)(/cotizar)?$').firstMatch(ruta);
    if (venta != null && p.metodo == (venta[2] == null ? 'PUT' : 'POST')) {
      final actual = ventas.firstWhere((v) => v['id'] == int.parse(venta[1]!));
      final c = _corregir(actual, p.cuerpo!);
      if (c.error != null) return invalido('lineas.0', c.error!);
      if (venta[2] != null) {
        return json({
          'data': {
            'total': c.total,
            'ganancia': 1,
            'lineas': c.lineas,
            'del_turno': delTurno,
          },
        });
      }
      final antes = actual['medio_pago'] as Json;
      actual['cambios'] = [
        {
          'fecha': '2026-11-28 12:00:00',
          'por': 'Ana Prueba',
          'total_anterior': actual['total'],
          'medio_anterior': antes['nombre'],
        },
      ];
      actual
        ..['lineas'] = c.lineas
        ..['total'] = c.total
        ..['medio_pago'] = medios.firstWhere(
          (m) => m['id'] == p.cuerpo!['medio_pago_id'],
        )
        ..['recibido'] = p.cuerpo!['recibido']
        ..['vuelto'] = 0
        ..['cliente'] = p.cuerpo!['cliente'];
      return json({'data': actual});
    }

    if (p.metodo == 'PUT' && RegExp(r'^abonos/\d+$').hasMatch(ruta)) {
      // Con menos monto la venta vuelve a deber.
      pagadas['cuentas-por-cobrar'] = {'total': 0, 'cuentas': <Json>[]};
      return json({'data': cuentas['cuentas-por-cobrar']});
    }

    if (RegExp(r'^abonos/\d+/anular$').hasMatch(ruta)) {
      return json({'data': cuentas['cuentas-por-cobrar']});
    }

    if (RegExp(r'^compras/\d+/recibir$').hasMatch(ruta)) {
      final compra = compras.firstWhere((c) => c['id'] == numero(1));
      compra['por_recibir'] = null;
      return json({'data': compra});
    }

    if (RegExp(r'^compras/\d+/(finalizar|devolver|reembolso)$')
        .hasMatch(ruta)) {
      final compra = compras.firstWhere((c) => c['id'] == numero(1));
      if (ruta.endsWith('finalizar')) {
        compra['por_recibir'] = null;
        compra['estado'] = 'incompleta';
      }
      return json({'data': compra});
    }

    if (RegExp(r'^compras/\d+/anular$').hasMatch(ruta)) {
      final compra = compras.firstWhere((c) => c['id'] == numero(1));
      compra['anulada'] = anulada;
      return json({'data': compra});
    }

    if (RegExp(r'^ventas/\d+/anular$').hasMatch(ruta)) {
      final venta = ventas.firstWhere((v) => v['id'] == numero(1));
      venta['anulada'] = anulada;
      final comprobante = venta['comprobante'] as Json?;
      comprobante?['nota_credito'] = <String, dynamic>{
        'id': 99,
        'tipo': 'nota_credito',
        'numero_completo': 'BC01-1',
        'estado': 'aceptado',
        'mensaje': null,
      };
      return json({'data': venta});
    }

    final contacto = RegExp(r'^(clientes|proveedores)(?:/(\d+))?$')
        .firstMatch(ruta);
    if (contacto != null) {
      final lista = contactos[contacto[1]]!;
      final id = int.tryParse(contacto[2] ?? '');
      switch (p.metodo) {
        case 'GET':
          return json({'data': lista});
        case 'POST':
          lista.add({...p.cuerpo!, 'id': 10 + lista.length});
          return json({'data': lista.last}, 201);
        case 'PUT':
          final actual = lista.firstWhere((c) => c['id'] == id)
            ..addAll(p.cuerpo!);
          return json({'data': actual});
        case 'DELETE':
          lista.removeWhere((c) => c['id'] == id);
          return http.Response('', 204);
      }
    }

    if (RegExp(r'^caja/movimientos/\d+/anular$').hasMatch(ruta)) {
      final movimiento = (caja!['movimientos'] as List).cast<Json>().firstWhere(
        (m) => m['id'] == numero(2),
      )..['anulado'] = true;
      caja!['egresos'] = 0;
      caja!['esperado'] =
          (caja!['esperado'] as num) + (movimiento['monto'] as num);
      return json({'data': caja});
    }

    if (p.metodo == 'DELETE' && ruta.startsWith('medios-pago/')) {
      medios.removeWhere((m) => m['id'] == numero(1));
      return http.Response('', 204);
    }

    if (ruta.startsWith('clasificaciones/')) {
      return p.metodo == 'DELETE'
          ? invalido('clasificacion', 'Hay productos que la usan.')
          : json({
              'data': {'id': numero(1), 'nombre': p.cuerpo!['nombre']},
            });
    }

    if (RegExp(r'^productos/\d+$').hasMatch(ruta) && p.metodo != 'GET') {
      final producto = productos.firstWhere((x) => x['id'] == numero(1));
      if (p.metodo == 'DELETE') {
        productos.remove(producto);
        return http.Response('', 204);
      }
      producto['nombre'] = p.cuerpo!['nombre'];
      return json({'data': producto});
    }

    if (RegExp(r'^productos/\d+/ajustes$').hasMatch(ruta)) {
      final producto = productos.firstWhere((x) => x['id'] == numero(1))
        ..['stock'] = p.cuerpo!['stock'] as num;
      return json({'data': producto});
    }

    if (RegExp(r'^presentaciones/\d+/precio$').hasMatch(ruta)) {
      final producto = _buscar(numero(1));
      (producto['presentaciones'] as List).firstWhere(
        (x) => x['id'] == numero(1),
      )['precio_venta'] = p.cuerpo!['precio_venta'] as num;
      return json({'data': producto});
    }

    return null;
  }

  /// Un DNI y un RUC conocidos; los demás no existen.
  Json _asistente(Map<String, String> consulta) =>
      switch (consulta['pregunta']) {
        '' => {
          'texto': '¡Hola! Toca una pregunta o escríbeme.',
          'sugerencias': [
            'Ventas de hoy',
            '¿Cuánto hay en caja?',
            'Crear un producto',
          ],
          'ir': null,
          'muestrame': null,
        },
        'Crear un producto' => {
          'texto': '**Crear un producto**\n1. Entra a **Productos**.',
          'sugerencias': ['¿Cómo se hace?'],
          'ir': 'productos',
          'muestrame': 'Crear un producto',
        },
        '¿Cuánto hay en caja?' => {
          'texto': 'La caja está **cerrada**.',
          'sugerencias': ['Abrir la caja'],
          'ir': 'caja',
          'muestrame': null,
        },
        final pregunta => {
          'texto': 'Me preguntaste: $pregunta',
          'sugerencias': <String>[],
          'ir': null,
          'muestrame': null,
        },
      };

  http.Response _documento(String numero) => switch (numero) {
    '00000001' => json({
      'data': {'nombre': 'ANA PRUEBA DEMO'},
    }),
    '20100000001' => json({
      'data': {
        'nombre': 'DISTRIBUIDORA PRUEBA SAC',
        'direccion': 'AV. PRUEBA 123',
        'estado': 'ACTIVO',
        'condicion': 'HABIDO',
      },
    }),
    _ => invalido('numero', 'No se encontraron datos de ese número.'),
  };

  http.Response _responder(Pedido p) {
    final propia = _gestion(p);
    if (propia != null) return propia;
    final ruta = p.ruta;

    if (p.metodo == 'GET' && ruta.startsWith('documentos/')) {
      return _documento(ruta.substring('documentos/'.length));
    }

    switch ('${p.metodo} $ruta') {
      case 'POST auth/login':
        return p.cuerpo!['password'] == 'secreta123'
            ? json({'token': 't1', 'usuario': usuario})
            : invalido('email', 'El correo o la contraseña no son correctos.');
      case 'GET auth/me':
        return json({'data': usuario});
      case 'GET asistente':
        return json({'data': _asistente(p.consulta)});
      case 'GET plan':
        return json({
          'data': {
            'codigo': 'bodega',
            'nombre': 'Bodega',
            'limites': {
              'usuarios': 4,
              'productos': 2000,
              'comprobantes_mes': 400,
              'consultas_mes': 100,
            },
            'uso': {
              'usuarios': 2,
              'productos': 40,
              'comprobantes_mes': 400,
              'consultas_mes': 3,
            },
          },
        });
      case 'POST auth/refresh':
        return json({'token': 't2'});
      case 'POST auth/logout':
        return http.Response('', 204);
      case 'PUT auth/perfil':
        return json({
          'data': {...usuario, 'name': p.cuerpo!['name']},
        });
      case 'GET productos':
        return json({
          'data': productos,
          'meta': {'last_page': 1},
        });
      case 'GET clasificaciones':
        return json({
          'data': p.consulta['tipo'] == 'categoria'
              ? [
                  {'id': 1, 'nombre': 'Abarrotes', 'hijas': <Json>[]},
                ]
              : <Json>[],
        });
      case 'POST productos':
        final nuevo = {
          ..._producto(9, p.cuerpo!['nombre'] as String, 'unidad', 0, 0, []),
          'presentaciones': [
            for (final (i, x)
                in (p.cuerpo!['presentaciones'] as List).cast<Json>().indexed)
              {...x, 'id': 90 + i},
          ],
        };
        productos.add(nuevo);
        return json({'data': nuevo}, 201);
      case 'GET ventas':
        return json({
          'data': ventas,
          'resumen': {
            'cantidad': ventas.length,
            'total': ventas.fold<num>(0, (s, v) => s + (v['total'] as num)),
            'ganancia': permisos.contains('ganancias.ver')
                ? ventas.length
                : null,
          },
        });
      case 'GET ventas/de-cliente/1':
        final suyas = [
          for (final v in ventas)
            if (v['cliente'] == 'Rosa Quispe') v,
        ];
        return json({
          'data': suyas,
          'resumen': {
            'cantidad': suyas.length,
            'total': suyas.fold<num>(0, (s, v) => s + (v['total'] as num)),
            'ganancia': null,
          },
        });
      case 'POST ventas/cotizar' || 'POST compras/cotizar':
        final c = _calcular(p.cuerpo!);
        if (c.error != null) return invalido('lineas.0', c.error!);
        final global = _rebaja(c.total, p.cuerpo!['descuento'] as Json?);
        return json({
          'data': {
            'total': c.total - global,
            'subtotal': c.total + _rebajado,
            'descuento': _rebajado + global,
            'regalos': _regalado,
            'ganancia': 1,
            'lineas': c.lineas,
          },
        });
      case 'POST ventas':
        final c = _calcular(p.cuerpo!);
        if (c.error != null) return invalido('lineas.0', c.error!);
        final global = _rebaja(c.total, p.cuerpo!['descuento'] as Json?);
        final cobrado = double.parse((c.total - global).toStringAsFixed(2));
        final pedido = p.cuerpo!['comprobante'] as Json?;
        if (pedido != null && sinFacturacion != null) {
          return invalido('configuracion', sinFacturacion!);
        }
        final recibido = p.cuerpo!['recibido'] as num?;
        final medio = medios.firstWhere(
          (m) => m['id'] == p.cuerpo!['medio_pago_id'],
        );
        if (medio['tipo'] == 'efectivo' && caja != null) {
          caja!['esperado'] = (caja!['esperado'] as num) + cobrado;
        }
        final venta = {
          'id': ventas.length + 1,
          'numero_completo': 'NV-00000${ventas.length + 1}',
          'fecha': '2026-11-28 10:00:00',
          'medio_pago': medio,
          'recibido': recibido,
          'vuelto': recibido == null
              ? 0
              : double.parse((recibido - cobrado).toStringAsFixed(2)),
          'cliente': p.cuerpo!['cliente'],
          'comprobante': pedido == null ? null : _emitir(pedido),
          'total': cobrado,
          'descuento': _rebajado + global,
          'regalos': _regalado,
          'ganancia': 1,
          'lineas': [
            for (final (i, l) in c.lineas.indexed)
              {
                ...l,
                'id': i + 1,
                'tipo': 'venta',
                'fecha': '2026-11-28 10:00:00',
              },
          ],
        };
        ventas.insert(0, venta);
        return json({'data': venta}, 201);
      case 'GET facturacion/catalogos':
        return json({
          'data': {
            'disponible': sinFacturacion == null,
            'motivo': sinFacturacion,
            'entorno': 'beta',
            'boleta_exige_cliente_desde': 700,
            'motivos_debito': {'01': 'Intereses por mora'},
          },
        });
      case 'GET facturacion/ubigeos':
        return json({
          'data': [
            for (final (codigo, distrito, provincia, departamento) in const [
              ('040101', 'Arequipa', 'Arequipa', 'Arequipa'),
              ('150101', 'Lima', 'Lima', 'Lima'),
              ('150122', 'Miraflores', 'Lima', 'Lima'),
            ])
              {
                'codigo': codigo,
                'distrito': distrito,
                'provincia': provincia,
                'departamento': departamento,
              },
          ],
        });
      case 'GET facturacion/configuracion':
        return json({'data': configuracion});
      case 'POST facturacion/configuracion':
        configuracion = {
          'ruc': '20000000001',
          'razon_social': 'BODEGA DE PRUEBA',
          'nombre_comercial': null,
          'direccion': 'Av. Prueba 123',
          'ubigeo': '150101',
          'departamento': 'Lima',
          'provincia': 'Lima',
          'distrito': 'Lima',
          'usuario_sol': 'MODDATOS',
          'entorno': 'beta',
          'certificado': {
            'titular': 'BODEGA DE PRUEBA',
            'vigente_hasta': '2028-01-31',
            'vencido': false,
          },
        };
        return json({'data': configuracion, 'advertencias': <String>[]});
      case 'GET facturacion/series':
        return json({'data': series});
      case 'POST facturacion/series':
        series.firstWhere(
          (s) => s['serie'] == p.cuerpo!['serie'],
        )['ultimo_numero'] = p.cuerpo!['ultimo_numero'];
        return json({'data': p.cuerpo});
      case 'GET medios-pago':
        return json({
          'data': p.consulta['todos'] == '1'
              ? medios
              : [
                  for (final m in medios)
                    if (m['activo'] == true) m,
                ],
        });
      case 'POST medios-pago':
        medios.add({...p.cuerpo!, 'id': medios.length + 1, 'activo': true});
        return json({'data': medios.last}, 201);
      case 'GET caja':
        return json({'data': caja});
      case 'POST caja/abrir':
        final apertura = p.cuerpo!['monto_apertura'] as num;
        caja = {
          'id': cierres.length + 1,
          'abierta': true,
          'abierta_el': '2026-11-28 08:00:00',
          'abierta_por': 'Ana Prueba',
          'cerrada_el': null,
          'monto_apertura': apertura,
          'cobros': <Json>[],
          'ingresos': 0,
          'egresos': 0,
          'esperado': apertura,
          'movimientos': <Json>[],
        };
        return json({'data': caja}, 201);
      case 'POST caja/movimientos':
        final monto = p.cuerpo!['monto'] as num;
        final ingreso = p.cuerpo!['tipo'] == 'ingreso';
        final campo = ingreso ? 'ingresos' : 'egresos';
        if (!ingreso && monto > (caja!['esperado'] as num)) {
          return invalido('monto', 'No hay tanto efectivo.');
        }
        caja![campo] = (caja![campo] as num) + monto;
        caja!['esperado'] =
            (caja!['esperado'] as num) + (ingreso ? monto : -monto);
        (caja!['movimientos'] as List).insert(0, <String, dynamic>{
          ...p.cuerpo!,
          'id': (caja!['movimientos'] as List).length + 1,
          'fecha': '2026-11-28 09:00:00',
          'usuario': 'Ana Prueba',
        });
        return json({'data': caja});
      case 'POST caja/cerrar':
        final contado = p.cuerpo!['monto_contado'] as num;
        final cerrada = {
          ...caja!,
          'abierta': false,
          'cerrada_el': '2026-11-28 20:00:00',
          'cerrada_por': 'Ana Prueba',
          'monto_contado': contado,
          'diferencia': contado - (caja!['esperado'] as num),
          'observacion': p.cuerpo!['observacion'],
        };
        cierres.insert(0, cerrada);
        caja = null;
        return json({'data': cerrada});
      case 'GET cajas':
        return json({'data': cierres});
      case 'POST compras':
        return json({
          'data': {'id': 1},
        }, 201);
      case 'GET permisos':
        return json({
          'data': [
            {
              'modulo': 'ventas',
              'nombre': 'Ventas',
              'acciones': [
                {'clave': 'ventas.ver', 'nombre': 'Ver las ventas'},
                {'clave': 'ventas.crear', 'nombre': 'Vender y cobrar'},
              ],
            },
          ],
        });
      case 'GET roles':
        return json({'data': roles});
      case 'POST roles':
        roles.add({'id': 8, 'usuarios': 0, ...p.cuerpo!});
        return json({'data': roles.last}, 201);
      case 'GET usuarios':
        return json({
          'data': [
            {
              'id': 1,
              'name': 'Ana Prueba',
              'email': 'ana@bodega.test',
              'es_dueno': true,
              'rol_id': null,
              'rol_nombre': 'Dueño',
              'activo': true,
            },
          ],
        });
      case 'POST usuarios':
        return json({'data': <String, Object>{}}, 201);
    }

    final emitir = RegExp(r'^ventas/(\d+)/comprobante$').firstMatch(ruta);
    if (emitir != null) {
      final venta = ventas.firstWhere((v) => v['id'] == int.parse(emitir[1]!));
      venta['comprobante'] = _emitir(p.cuerpo!['comprobante'] as Json);
      return json({'data': venta});
    }

    final enviar = RegExp(r'^comprobantes/(\d+)/enviar$').firstMatch(ruta);
    final listado = comprobantes[int.tryParse(enviar?[1] ?? '')];
    if (listado != null) {
      listado['sunat'] = {'estado': 'aceptado', 'mensaje': 'Aceptada'};
      return json({'data': listado});
    }
    if (enviar != null) {
      final comprobante =
          ventas
                .map((v) => v['comprobante'] as Json?)
                .firstWhere((c) => c?['id'] == int.parse(enviar[1]!))!
            ..['estado'] = 'aceptado';
      return json({
        'data': {
          ...comprobante,
          'sunat': {'estado': 'aceptado', 'mensaje': 'Aceptada'},
        },
      });
    }

    final unComprobante = RegExp(r'^comprobantes/(\d+)$').firstMatch(ruta);
    if (unComprobante != null) {
      return json({'data': comprobantes[int.parse(unComprobante[1]!)]});
    }

    final unaVenta = RegExp(r'^ventas/(\d+)$').firstMatch(ruta);
    if (unaVenta != null) {
      return json({
        'data': ventas.firstWhere((v) => v['id'] == int.parse(unaVenta[1]!)),
      });
    }

    if (RegExp(r'^(comprobantes|ventas)/\d+/pdf$').hasMatch(ruta)) {
      return http.Response.bytes(
        utf8.encode('%PDF-1.4 prueba'),
        200,
        headers: {'content-type': 'application/pdf'},
      );
    }

    final codigo = RegExp(r'^productos/codigo/(.+)$').firstMatch(ruta);
    if (codigo != null) {
      for (final producto in productos) {
        if ((producto['presentaciones'] as List).any(
          (x) => x['codigo_barras'] == codigo[1],
        )) {
          return json({'data': producto});
        }
      }
      return json({'message': 'El código no está registrado.'}, 404);
    }

    final asignar = RegExp(r'^presentaciones/(\d+)/codigo$').firstMatch(ruta);
    if (asignar != null) {
      final id = int.parse(asignar[1]!);
      final producto = _buscar(id);
      (producto['presentaciones'] as List).firstWhere(
        (x) => x['id'] == id,
      )['codigo_barras'] = p.cuerpo!['codigo_barras'];
      return json({'data': producto});
    }

    if (ruta.endsWith('/movimientos')) return json({'data': <Json>[]});

    final uno = RegExp(r'^productos/(\d+)$').firstMatch(ruta);
    if (uno != null) {
      return json({
        'data': productos.firstWhere((x) => x['id'] == int.parse(uno[1]!)),
      });
    }

    return json({'message': 'Sin imitar: $p'}, 500);
  }
}

/// La app entera sobre el servidor imitado.
Future<AlmacenEnMemoria> abrirApp(
  WidgetTester tester,
  ServidorFalso servidor, {
  bool conSesion = true,
  AlmacenEnMemoria? almacenGuardado,
  HuellaFalsa? huella,
  Size tamano = const Size(360, 740),
  double letra = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = tamano;
  tester.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final almacen = almacenGuardado ?? AlmacenEnMemoria();
  if (conSesion) almacen.valores['token'] = 't1';
  final api = ApiClient(
    almacen: almacen,
    cliente: servidor.cliente,
    servidorPorDefecto: direccion,
  );

  await tester.pumpWidget(
    MyApp(
      sesion: SesionApi(api, huella: huella),
      crearRepositorios: () => Repositorios.api(api),
      consulta: ConsultaApi(api),
    ),
  );
  await tester.pumpAndSettle();
  return almacen;
}

Future<void> tocar(WidgetTester tester, Finder objetivo) async {
  await tester.ensureVisible(objetivo);
  await tester.pumpAndSettle();
  await tester.tap(objetivo);
  await tester.pumpAndSettle();
}

/// Abre la hoja de filtros, hace [cambios] y la aplica.
Future<void> filtrar(
  WidgetTester tester,
  Future<void> Function() cambios,
) async {
  await tocar(tester, find.byTooltip('Filtros'));
  await cambios();
  await tocar(tester, find.text('Aplicar filtros'));
}

/// Abre "Acciones" y toca una de sus opciones.
Future<void> accion(WidgetTester tester, String nombre) async {
  await tocar(tester, find.text('Acciones'));
  await tocar(tester, find.byTooltip(nombre));
}

/// Cierra una hoja de abajo tocando afuera.
Future<void> cerrarHoja(WidgetTester tester) async {
  await tester.tapAt(const Offset(5, 5));
  await tester.pumpAndSettle();
}

Finder enElMenu(String texto) =>
    find.descendant(of: find.byType(MenuLateral), matching: find.text(texto));

/// En el celular el menú está escondido.
Future<void> abrirMenu(WidgetTester tester) async {
  if (find.byType(MenuLateral).evaluate().isEmpty) {
    await tocar(tester, find.byTooltip('Abrir menú'));
  }
}

/// Baja por el menú hasta ver [titulo].
Future<void> buscarEnElMenu(WidgetTester tester, String titulo) =>
    tester.scrollUntilVisible(
      enElMenu(titulo),
      100,
      scrollable: find
          .descendant(
            of: find.byType(MenuLateral),
            matching: find.byType(Scrollable),
          )
          .first,
    );

Finder enLaBarra(String texto) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(texto));

/// Abre un módulo con la navegación que esté puesta.
Future<void> irA(WidgetTester tester, String titulo) async {
  final lateral =
      find.byType(MenuLateral).evaluate().isNotEmpty ||
      find.byTooltip('Abrir menú').evaluate().isNotEmpty;
  if (lateral) {
    await abrirMenu(tester);
    await buscarEnElMenu(tester, titulo);
    return tocar(tester, enElMenu(titulo));
  }
  if (enLaBarra(titulo).evaluate().isNotEmpty) {
    return tocar(tester, enLaBarra(titulo));
  }
  await tocar(tester, enLaBarra('Más'));
  await tester.scrollUntilVisible(find.text(titulo), 100);
  await tocar(tester, find.text(titulo));
}

/// Desde el perfil, cambia la barra de abajo por el menú lateral.
Future<void> usarMenuLateral(WidgetTester tester) async {
  await tocar(tester, find.byType(CircleAvatar));
  await tocar(tester, find.text('Ver perfil'));
  await tester.scrollUntilVisible(
    find.text('Menú lateral'),
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await tocar(tester, find.text('Menú lateral'));
}

/// Lo que hace una pistola lectora: escribe el código y manda Enter.
Future<void> pistola(WidgetTester tester, String codigo) async {
  await tester.enterText(
    find.widgetWithText(TextField, 'Escanea o escribe el código'),
    codigo,
  );
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

/// Escribe en el campo con esa llave.
Future<void> escribirEn(WidgetTester tester, String clave, String texto) async {
  await tester.enterText(find.byKey(Key(clave)), texto);
  await tester.pumpAndSettle();
}

/// La huella del teléfono, que responde lo que se le diga.
class HuellaFalsa implements Huella {
  HuellaFalsa({this.hay = true, this.acepta = true});

  /// El teléfono tiene huella registrada.
  bool hay;

  @override
  Future<bool> get disponible async => hay;

  /// Lo que responde cuando se la pide.
  bool acepta;
  int pedidas = 0;

  @override
  Future<bool> verificar(String motivo) async {
    pedidas++;
    return acepta;
  }
}
