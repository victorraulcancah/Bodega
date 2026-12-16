/// Convierte entre el JSON de la API y las entidades de la app.
library;

import 'package:intl/intl.dart';

import '../../core/network/api_client.dart';
import '../../domain/entities/acceso.dart';
import '../../domain/entities/caja.dart';
import '../../domain/entities/cotizacion.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/lineas.dart';
import '../../domain/entities/producto.dart';
import '../../domain/entities/resumen_dashboard.dart';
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
    funciones: (json['funciones'] as List?)?.cast<String>().toSet(),
    bodega: empresa?['nombre'] as String? ?? '',
    venceEl: vence == null ? null : DateTime.parse(vence),
    diasPorVencer: empresa?['situacion'] == 'por_vencer'
        ? empresa!['dias_restantes'] as int?
        : null,
  );
}

PlanBodega planDe(Json json) => PlanBodega(
  nombre: json['nombre'] as String,
  limites: {
    for (final e in (json['limites'] as Json).entries) e.key: e.value as int,
  },
  uso: {for (final e in (json['uso'] as Json).entries) e.key: e.value as int},
);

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
    tipoIgv: TipoIgv.values.byName(json['tipo_igv'] as String? ?? 'gravado'),
  );
}

Json nuevoProductoAJson(NuevoProducto p) => {
  'nombre': p.nombre,
  'categoria_id': p.categoriaId,
  'subcategoria_id': p.subcategoriaId,
  'marca_id': p.marcaId,
  'submarca_id': p.submarcaId,
  'unidad_base': p.unidadBase.name,
  'tipo_igv': p.tipoIgv.name,
  'presentaciones': [
    for (final x in p.presentaciones)
      {
        // Solo las que ya existen dicen cuál son.
        if (x.id > 0) 'id': x.id,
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
    tipo: TipoMovimiento.values.firstWhere((t) => t.clave == json['tipo']),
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
    motivo: json['motivo'] as String?,
    id: json['id'] as int?,
    productoId: json['producto_id'] as int?,
    presentacionId: json['presentacion_id'] as int?,
    descuento: _numeroONulo(json['descuento']) ?? 0,
    regalo: json['regalo'] as bool? ?? false,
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
  comprobante: switch (json['comprobante']) {
    final Json c => _comprobante(c, c),
    _ => null,
  },
  pagado: _numero(json['pagado']),
  anulada: anulacionDe(json['anulada']),
  medioId: (json['medio_pago'] as Json)['id'] as int?,
  clienteId: json['cliente_id'] as int?,
  descuento: _numeroONulo(json['descuento']) ?? 0,
  regalos: _numeroONulo(json['regalos']) ?? 0,
  cambios: [
    for (final c in lista(json['cambios']))
      CambioVenta(
        fecha: DateTime.parse(c['fecha'] as String),
        por: c['por'] as String?,
        totalAnterior: _numero(c['total_anterior']),
        medioAnterior: c['medio_anterior'] as String,
      ),
  ],
);

Anulacion? anulacionDe(Object? json) => json is Json
    ? Anulacion(
        fecha: DateTime.parse(json['fecha'] as String),
        motivo: json['motivo'] as String? ?? '',
        por: json['por'] as String?,
      )
    : null;

/// Como los llama la API: "nota_credito" es [TipoComprobante.notaCredito].
String claveComprobante(TipoComprobante tipo) => switch (tipo) {
  TipoComprobante.notaCredito => 'nota_credito',
  TipoComprobante.notaDebito => 'nota_debito',
  _ => tipo.name,
};

TipoComprobante _tipoComprobante(String clave) =>
    TipoComprobante.values.firstWhere((t) => claveComprobante(t) == clave);

ComprobanteResumen comprobanteResumenDe(Json json) {
  final cliente = json['cliente'] as Json;
  final documento = cliente['num_doc'] as String?;

  return ComprobanteResumen(
    datos: comprobanteDe(json),
    fecha: DateTime.parse(json['fecha_emision'] as String),
    cliente: cliente['nombre'] as String,
    // "00000000" es una boleta sin documento.
    documento: documento == '00000000' ? null : documento,
    total: _numero((json['totales'] as Json)['total']),
    ventaId: json['venta_id'] as int?,
  );
}

ComprobanteCompleto comprobanteCompletoDe(Json json) {
  final totales = json['totales'] as Json;
  final afectado = json['afectado'] as Json?;

  return ComprobanteCompleto(
    resumen: comprobanteResumenDe(json),
    lineas: [
      for (final d in lista(json['detalles']))
        (
          descripcion: d['descripcion'] as String,
          cantidad: _numero(d['cantidad']),
          total: _numero(d['total']),
        ),
    ],
    gravadas: _numero(totales['gravadas']),
    exoneradas: _numero(totales['exoneradas']),
    inafectas: _numero(totales['inafectas']),
    igv: _numero(totales['igv']),
    afecta: afectado?['numero_completo'] as String?,
    motivo: afectado?['motivo_descripcion'] as String?,
  );
}

ComprobanteVenta _comprobante(Json json, Json sunat) => ComprobanteVenta(
  id: json['id'] as int,
  tipo: _tipoComprobante(json['tipo'] as String),
  numero: json['numero_completo'] as String,
  estado: EstadoSunat.values.byName(sunat['estado'] as String),
  mensaje: sunat['mensaje'] as String?,
  notaCredito: switch (json['nota_credito']) {
    final Json nota => _comprobante(nota, nota),
    _ => null,
  },
);

/// Un comprobante completo: lo de SUNAT viene aparte.
ComprobanteVenta comprobanteDe(Json json) =>
    _comprobante(json, json['sunat'] as Json);

Json comprobanteAJson(DatosComprobante datos) {
  final cliente = {
    if (datos.documento.isNotEmpty) 'num_doc': datos.documento,
    if (datos.nombre.isNotEmpty) 'nombre': datos.nombre,
    if (datos.direccion.isNotEmpty) 'direccion': datos.direccion,
  };
  final vence = datos.vence;

  return {
    'tipo': datos.tipo.name,
    if (cliente.isNotEmpty) 'cliente': cliente,
    if (vence != null) 'vence': DateFormat('yyyy-MM-dd').format(vence),
  };
}

SituacionFacturacion situacionDe(Json json) => SituacionFacturacion(
  disponible: json['disponible'] as bool,
  motivo: json['motivo'] as String?,
  pruebas: json['entorno'] == 'beta',
  exigeClienteDesde: _numeroONulo(json['boleta_exige_cliente_desde']),
);

ConfiguracionSunat configuracionSunatDe(Json json) {
  final certificado = json['certificado'] as Json;
  String texto(String campo) => json[campo] as String? ?? '';

  return ConfiguracionSunat(
    ruc: texto('ruc'),
    razonSocial: texto('razon_social'),
    nombreComercial: json['nombre_comercial'] as String?,
    direccion: texto('direccion'),
    ubigeo: texto('ubigeo'),
    departamento: texto('departamento'),
    provincia: texto('provincia'),
    distrito: texto('distrito'),
    usuarioSol: texto('usuario_sol'),
    produccion: json['entorno'] == 'produccion',
    certificado: Certificado(
      titular: certificado['titular'] as String?,
      vence: DateTime.parse(certificado['vigente_hasta'] as String),
      vencido: certificado['vencido'] as bool? ?? false,
    ),
  );
}

/// Los campos del formulario; lo que va vacío no se envía.
Map<String, String> datosSunatACampos(DatosSunat d) => {
  for (final MapEntry(:key, :value) in {
    'ruc': d.ruc,
    'razon_social': d.razonSocial,
    'nombre_comercial': d.nombreComercial,
    'direccion': d.direccion,
    'ubigeo': d.ubigeo,
    'departamento': d.departamento,
    'provincia': d.provincia,
    'distrito': d.distrito,
    'usuario_sol': d.usuarioSol,
    'clave_sol': d.claveSol,
    'entorno': d.produccion ? 'produccion' : 'beta',
  }.entries)
    if (value.isNotEmpty) key: value,
};

Serie serieDe(Json json) => Serie(
  tipo: json['tipo'] as String,
  serie: json['serie'] as String,
  ultimoNumero: json['ultimo_numero'] as int,
);

ResumenVentas resumenDe(Json json) => ResumenVentas(
  cantidad: json['cantidad'] as int,
  total: _numero(json['total']),
  ganancia: _numeroONulo(json['ganancia']),
);

Cotizacion cotizacionDe(Json json) => Cotizacion(
  total: _numero(json['total']),
  delTurno: json['del_turno'] as bool? ?? true,
  subtotal: _numeroONulo(json['subtotal']) ?? 0,
  descuento: _numeroONulo(json['descuento']) ?? 0,
  regalos: _numeroONulo(json['regalos']) ?? 0,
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
        descuento: _numeroONulo(l['descuento']) ?? 0,
        regalo: l['regalo'] as bool? ?? false,
      ),
  ],
);

Json lineaVentaAJson(LineaVenta linea) {
  final suelto = linea.suelto;

  // La que la venta ya tenía: basta decir cuál y cuántas quedan.
  if (linea.lineaId != null) {
    return {
      'linea_id': linea.lineaId,
      if (suelto == null) 'cantidad': linea.cantidad,
    };
  }

  final base = suelto != null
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

  return {
    ...base,
    if (linea.descuento != null) 'descuento': descuentoAJson(linea.descuento!),
    if (linea.regalo) 'regalo': true,
  };
}

Json descuentoAJson(Descuento descuento) => {
  'tipo': descuento.tipo.name,
  'valor': descuento.valor,
};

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
          id: m['id'] as int? ?? 0,
          automatico: m['automatico'] as bool? ?? false,
          anulado: m['anulado'] as bool? ?? false,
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

Compra compraDe(Json json) {
  final deuda = json['deuda'] as Json?;
  final vence = deuda?['vence'] as String?;
  final pago = json['pago'] as Json?;
  final porRecibir = json['por_recibir'];
  final dinero = json['dinero'] as Json?;

  LineaPorRecibir pendiente(Json l) => LineaPorRecibir(
    indice: (l['indice'] as int?) ?? 0,
    producto: l['producto'] as String,
    presentacion: l['presentacion'] as String,
    pedido: l['pedido'] == null ? null : _numero(l['pedido']),
    cantidad: _numero(l['cantidad']),
    importe: _numero(l['importe']),
  );

  return Compra(
    id: json['id'] as int,
    fecha: DateTime.parse(json['fecha'] as String),
    total: _numero(json['total']),
    lineas: [for (final l in lista(json['lineas'])) movimientoDe(l)],
    proveedor: json['proveedor'] as String?,
    deuda: deuda == null
        ? null
        : DeudaCompra(
            monto: _numero(deuda['monto']),
            pagado: _numero(deuda['pagado']),
            vence: vence == null ? null : DateTime.parse(vence),
          ),
    anulada: anulacionDe(json['anulada']),
    medio: pago?['medio'] as String?,
    pagos: [
      for (final p in lista(pago?['detalle'] ?? const []))
        (medio: p['medio'] as String, monto: _numero(p['monto'])),
    ],
    deCaja: pago?['de_caja'] == true,
    porRecibir: porRecibir == null
        ? null
        : [for (final l in lista(porRecibir)) pendiente(l)],
    estado:
        EstadoCompra.values
            .where((e) => e.clave == json['estado'])
            .firstOrNull ??
        (json['anulada'] != null
            ? EstadoCompra.anulada
            : porRecibir != null
            ? EstadoCompra.porRecibir
            : EstadoCompra.recibida),
    noLlego: [for (final l in lista(json['no_llego'] ?? const [])) pendiente(l)],
    devolvible: [
      for (final l in lista(json['devolvible'] ?? const []))
        LineaDevolvible(
          id: l['linea_id'] as int,
          producto: l['producto'] as String,
          presentacion: l['presentacion'] as String,
          cantidad: _numero(l['cantidad']),
        ),
    ],
    dinero: dinero == null
        ? null
        : DineroCompra(
            pagado: _numero(dinero['pagado']),
            debe: _numero(dinero['debe']),
            porDevolverte: _numero(dinero['por_devolverte']),
            devuelto: _numero(dinero['devuelto']),
          ),
  );
}

Contacto contactoDe(Json json) => Contacto(
  id: json['id'] as int,
  nombre: json['nombre'] as String,
  documento: json['documento'] as String?,
  telefono: json['telefono'] as String?,
  direccion: json['direccion'] as String?,
);

EstadoCuenta estadoCuentaDe(Json json) {
  final limite = (json['cliente'] as Json)['limite_credito'];
  final disponible = json['disponible'];

  return EstadoCuenta(
    deuda: _numero(json['deuda']),
    aFavor: _numero(json['a_favor']),
    limiteCredito: limite == null ? null : _numero(limite),
    disponible: disponible == null ? null : _numero(disponible),
    movimientos: [
      for (final m in lista(json['movimientos']))
        (
          fecha: DateTime.parse(m['fecha'] as String),
          concepto: m['concepto'] as String,
          cargo: _numero(m['cargo']),
          abono: _numero(m['abono']),
          saldo: _numero(m['saldo']),
        ),
    ],
  );
}

Cuentas cuentasDe(Json json) => Cuentas(
  total: _numero(json['total']),
  aFavor: [
    for (final f in json['a_favor'] == null ? <Json>[] : lista(json['a_favor']))
      (
        contactoId: (f['contacto'] as Json)['id'] as int,
        nombre: (f['contacto'] as Json)['nombre'] as String,
        saldo: _numero(f['saldo']),
      ),
  ],
  personas: [
    for (final c in lista(json['cuentas']))
      CuentaPersona(
        contactoId: (c['contacto'] as Json)['id'] as int?,
        nombre: (c['contacto'] as Json)['nombre'] as String,
        telefono: (c['contacto'] as Json)['telefono'] as String?,
        saldo: _numero(c['saldo']),
        documentos: [for (final d in lista(c['documentos'])) _documentoDe(d)],
      ),
  ],
);

DocumentoCuenta _documentoDe(Json json) {
  final vence = json['vence'] as String?;

  return DocumentoCuenta(
    id: json['id'] as int,
    concepto: json['concepto'] as String,
    fecha: DateTime.parse(json['fecha'] as String),
    vence: vence == null ? null : DateTime.parse(vence),
    manual: json['manual'] as bool? ?? false,
    total: _numero(json['total']),
    saldo: _numero(json['saldo']),
    abonos: [
      for (final a in lista(json['abonos']))
        Abono(
          id: a['id'] as int,
          monto: _numero(a['monto']),
          medio: a['medio'] as String,
          fecha: DateTime.parse(a['fecha'] as String),
          medioId: a['medio_pago_id'] as int?,
          enEfectivo: a['en_efectivo'] as bool? ?? false,
          deAnticipo: a['de_anticipo'] as bool? ?? false,
          delTurno: a['del_turno'] as bool? ?? true,
        ),
    ],
  );
}

ResumenDashboard resumenDashboardDe(Json json) => ResumenDashboard(
  ventasHoy: _numeroONulo(json['ventas_hoy']),
  comprasHoy: _numeroONulo(json['compras_hoy']),
  gananciaHoy: _numeroONulo(json['ganancia_hoy']),
  enCaja: _numeroONulo(json['en_caja']),
  porCobrar: _numeroONulo(json['por_cobrar']),
  porPagar: _numeroONulo(json['por_pagar']),
  semana: [
    for (final d in lista(json['semana']))
      (fecha: DateTime.parse(d['fecha'] as String), total: _numero(d['total'])),
  ],
  masVendidos: [
    for (final p in lista(json['mas_vendidos']))
      (label: p['producto'] as String, value: _numero(p['importe'])),
  ],
);

Ganancias gananciasDe(Json json) => Ganancias(
  cantidad: json['cantidad'] as int,
  total: _numero(json['total']),
  costo: _numero(json['costo']),
  ganancia: _numero(json['ganancia']),
  porDia: [
    for (final d in lista(json['por_dia']))
      (
        fecha: DateTime.parse(d['fecha'] as String),
        total: _numero(d['total']),
        ganancia: _numero(d['ganancia']),
      ),
  ],
  porProducto: [
    for (final p in lista(json['por_producto']))
      (
        producto: p['producto'] as String,
        unidad: UnidadBase.values.byName(p['unidad_base'] as String),
        unidades: _numero(p['unidades']),
        importe: _numero(p['importe']),
        ganancia: _numero(p['ganancia']),
      ),
  ],
);

ResumenAlmacen resumenAlmacenDe(Json json) => ResumenAlmacen(
  productos: json['productos'] as int,
  sinStock: json['sin_stock'] as int,
  valor: _numeroONulo(json['valor']),
);
