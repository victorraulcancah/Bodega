/// Convierte entre el JSON de la API y las entidades de la app.
library;

import '../../core/network/api_client.dart';
import '../../domain/entities/acceso.dart';
import '../../domain/entities/caja.dart';
import '../../domain/entities/cotizacion.dart';
import '../../domain/entities/lineas.dart';
import '../../domain/entities/producto.dart';
import '../../domain/entities/sesion.dart';
import '../../domain/entities/venta.dart';

double _numero(Object? valor) => (valor as num?)?.toDouble() ?? 0;

double? _numeroONulo(Object? valor) => (valor as num?)?.toDouble();

List<Json> lista(Object? valor) => (valor as List? ?? const []).cast<Json>();

Usuario usuarioDe(Json json) {
  final empresa = json['empresa'] as Json?;
  final vence = empresa?['vence_el'] as String?;

  return Usuario(
    id: json['id'] as int,
    nombre: json['name'] as String,
    email: json['email'] as String,
    rol: json['rol'] as String,
    rolNombre: json['rol_nombre'] as String? ?? '',
    permisos: {...(json['permisos'] as List? ?? const []).cast<String>()},
    bodega: empresa?['nombre'] as String? ?? '',
    venceEl: vence == null ? null : DateTime.parse(vence),
    diasPorVencer: empresa?['situacion'] == 'por_vencer'
        ? empresa!['dias_restantes'] as int?
        : null,
  );
}

Presentacion presentacionDe(Json json) => Presentacion(
  id: json['id'] as int,
  nombre: json['nombre'] as String,
  codigoSunat: json['codigo_sunat'] as String? ?? 'NIU',
  factor: _numero(json['factor']),
  seCompra: json['se_compra'] as bool,
  seVende: json['se_vende'] as bool,
  precioVenta: _numero(json['precio_venta']),
  codigoBarras: json['codigo_barras'] as String?,
);

Producto productoDe(Json json) {
  String? nombre(String campo) => (json[campo] as Json?)?['nombre'] as String?;

  return Producto(
    id: json['id'] as int,
    nombre: json['nombre'] as String,
    categoria: nombre('categoria') ?? '',
    subcategoria: nombre('subcategoria'),
    marca: nombre('marca'),
    submarca: nombre('submarca'),
    unidadBase: UnidadBase.values.byName(json['unidad_base'] as String),
    presentaciones: [
      for (final p in lista(json['presentaciones'])) presentacionDe(p),
    ],
    stock: _numero(json['stock']),
    costoPromedio: _numeroONulo(json['costo_promedio']),
  );
}

Json nuevoProductoAJson(NuevoProducto p) => {
  'nombre': p.nombre,
  'categoria_id': p.categoriaId,
  'subcategoria_id': p.subcategoriaId,
  'marca_id': p.marcaId,
  'submarca_id': p.submarcaId,
  'unidad_base': p.unidadBase.name,
  'presentaciones': [
    for (final x in p.presentaciones)
      {
        'nombre': x.nombre,
        'codigo_sunat': x.codigoSunat,
        'factor': x.factor,
        'se_compra': x.seCompra,
        'se_vende': x.seVende,
        'precio_venta': x.precioVenta,
        'codigo_barras': x.codigoBarras,
      },
  ],
};

Clasificacion clasificacionDe(Json json) => Clasificacion(
  id: json['id'] as int,
  nombre: json['nombre'] as String,
  hijas: [for (final h in lista(json['hijas'])) clasificacionDe(h)],
);

Movimiento movimientoDe(Json json) {
  final unidad = json['unidad_base'] as String?;

  return Movimiento(
    tipo: TipoMovimiento.values.byName(json['tipo'] as String),
    fecha: DateTime.parse(json['fecha'] as String),
    producto: json['producto'] as String,
    presentacion: json['presentacion'] as String,
    cantidad: _numero(json['cantidad']),
    unidadesBase: _numero(json['unidades_base']),
    importe: _numeroONulo(json['importe']),
    ganancia: _numeroONulo(json['ganancia']),
    stockResultante: _numero(json['stock_resultante']),
    suelto: json['suelto'] as bool? ?? false,
    unidad: unidad == null ? null : UnidadBase.values.byName(unidad),
  );
}

Venta ventaDe(Json json) => Venta(
  id: json['id'] as int,
  numero: json['numero_completo'] as String,
  fecha: DateTime.parse(json['fecha'] as String),
  lineas: [for (final l in lista(json['lineas'])) movimientoDe(l)],
  medio: (json['medio_pago'] as Json)['nombre'] as String,
  tipo: TipoPago.values.byName((json['medio_pago'] as Json)['tipo'] as String),
  recibido: _numeroONulo(json['recibido']),
  vuelto: _numero(json['vuelto']),
  cliente: json['cliente'] as String?,
  total: _numero(json['total']),
  ganancia: _numeroONulo(json['ganancia']),
);

ResumenVentas resumenDe(Json json) => ResumenVentas(
  cantidad: json['cantidad'] as int,
  total: _numero(json['total']),
  ganancia: _numeroONulo(json['ganancia']),
);

Cotizacion cotizacionDe(Json json) => Cotizacion(
  total: _numero(json['total']),
  ganancia: _numeroONulo(json['ganancia']),
  lineas: [
    for (final l in lista(json['lineas']))
      LineaCotizada(
        cantidad: _numero(l['cantidad']),
        unidadesBase: _numero(l['unidades_base']),
        importe: _numero(l['importe']),
        ganancia: _numeroONulo(l['ganancia']),
        stockResultante: _numero(l['stock_resultante']),
        costoPromedio: _numeroONulo(l['costo_promedio']),
        regla: l['regla'] as String?,
      ),
  ],
);

Json lineaVentaAJson(LineaVenta linea) {
  final suelto = linea.suelto;

  return suelto != null
      ? {
          'producto_id': linea.producto.id,
          'suelto': {
            'modo': suelto.modo.name,
            'valor': suelto.valor,
            'redondear': suelto.redondear,
          },
        }
      : {
          'presentacion_id': linea.presentacion.id,
          'cantidad': linea.cantidad,
          // Sin rebaja manda el precio que tenga el servidor.
          if (linea.precio != null) 'precio': linea.precio,
        };
}

Json lineaCompraAJson(LineaCompra linea) => {
  'presentacion_id': linea.presentacion.id,
  'cantidad': linea.cantidad,
  if (linea.costoTotal != null)
    'costo_total': linea.costoTotal
  else
    'costo_unitario': linea.costoUnitario,
};

ModuloPermisos moduloPermisosDe(Json json) => ModuloPermisos(
  modulo: json['modulo'] as String,
  nombre: json['nombre'] as String,
  acciones: [
    for (final a in lista(json['acciones']))
      (clave: a['clave'] as String, nombre: a['nombre'] as String),
  ],
);

Rol rolDe(Json json) => Rol(
  id: json['id'] as int,
  nombre: json['nombre'] as String,
  permisos: {...(json['permisos'] as List).cast<String>()},
  usuarios: json['usuarios'] as int? ?? 0,
);

Empleado empleadoDe(Json json) => Empleado(
  id: json['id'] as int,
  nombre: json['name'] as String,
  email: json['email'] as String,
  esDueno: json['es_dueno'] as bool,
  rolId: json['rol_id'] as int?,
  rolNombre: json['rol_nombre'] as String,
  activo: json['activo'] as bool,
);

MedioPago medioPagoDe(Json json) => MedioPago(
  id: json['id'] as int,
  nombre: json['nombre'] as String,
  tipo: TipoPago.values.byName(json['tipo'] as String),
  detalle: json['detalle'] as String?,
  activo: json['activo'] as bool,
);

Caja cajaDe(Json json) {
  final cerrada = json['cerrada_el'] as String?;

  return Caja(
    id: json['id'] as int,
    abierta: json['abierta'] as bool,
    abiertaEl: DateTime.parse(json['abierta_el'] as String),
    abiertaPor: json['abierta_por'] as String?,
    cerradaEl: cerrada == null ? null : DateTime.parse(cerrada),
    cerradaPor: json['cerrada_por'] as String?,
    apertura: _numero(json['monto_apertura']),
    cobros: [
      for (final c in lista(json['cobros']))
        CobroCaja(
          nombre: c['nombre'] as String,
          tipo: TipoPago.values.byName(c['tipo'] as String),
          total: _numero(c['total']),
          cantidad: c['cantidad'] as int,
        ),
    ],
    ingresos: _numero(json['ingresos']),
    egresos: _numero(json['egresos']),
    esperado: _numero(json['esperado']),
    contado: _numeroONulo(json['monto_contado']),
    diferencia: _numeroONulo(json['diferencia']),
    observacion: json['observacion'] as String?,
    movimientos: [
      for (final m in lista(json['movimientos']))
        MovimientoCaja(
          tipo: TipoCaja.values.byName(m['tipo'] as String),
          monto: _numero(m['monto']),
          motivo: m['motivo'] as String,
          fecha: DateTime.parse(m['fecha'] as String),
          usuario: m['usuario'] as String?,
        ),
    ],
  );
}

CajaCerrada cajaCerradaDe(Json json) => CajaCerrada(
  id: json['id'] as int,
  abiertaEl: DateTime.parse(json['abierta_el'] as String),
  cerradaEl: DateTime.parse(json['cerrada_el'] as String),
  cerradaPor: json['cerrada_por'] as String?,
  esperado: _numero(json['esperado']),
  contado: _numero(json['monto_contado']),
  diferencia: _numero(json['diferencia']),
);
