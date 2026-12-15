import 'dart:typed_data';

/// El comprobante electrónico que puede acompañar a una venta. Los nombres
/// coinciden con los de la API.
enum TipoComprobante {
  boleta('Boleta'),
  factura('Factura'),

  /// La que anula; no se elige al vender.
  notaCredito('Nota de crédito'),

  /// Un cargo adicional sobre una boleta o factura.
  notaDebito('Nota de débito');

  const TipoComprobante(this.nombre);

  final String nombre;

  /// Las que se pueden pedir para una venta.
  static const deVenta = [boleta, factura];
}

/// Lo que se pide para emitir. El servidor decide si los datos alcanzan.
class DatosComprobante {
  final TipoComprobante tipo;

  /// DNI o RUC del cliente.
  final String documento;
  final String nombre;
  final String direccion;

  /// En la factura fiada: cuándo paga.
  final DateTime? vence;

  const DatosComprobante(
    this.tipo, {
    this.documento = '',
    this.nombre = '',
    this.direccion = '',
    this.vence,
  });
}

enum EstadoSunat {
  pendiente('Pendiente de envío a SUNAT'),
  aceptado('Aceptado por SUNAT'),
  observado('Aceptado con observaciones'),
  rechazado('Rechazado por SUNAT'),
  error('No llegó a SUNAT');

  const EstadoSunat(this.nombre);

  final String nombre;

  bool get sePuedeEnviar => this == pendiente || this == error;
}

/// La boleta o factura de una venta.
class ComprobanteVenta {
  final int id;
  final TipoComprobante tipo;

  /// "B001-25".
  final String numero;
  final EstadoSunat estado;

  /// Lo que respondió SUNAT.
  final String? mensaje;

  /// La que lo anuló.
  final ComprobanteVenta? notaCredito;

  const ComprobanteVenta({
    required this.id,
    required this.tipo,
    required this.numero,
    required this.estado,
    this.mensaje,
    this.notaCredito,
  });
}

/// Si la bodega ya puede emitir.
class SituacionFacturacion {
  final bool disponible;

  /// Por qué no puede.
  final String? motivo;

  /// En el entorno de pruebas los comprobantes no valen.
  final bool pruebas;

  /// Desde este total la boleta debe identificar al cliente.
  final double? exigeClienteDesde;

  const SituacionFacturacion({
    required this.disponible,
    this.motivo,
    this.pruebas = false,
    this.exigeClienteDesde,
  });
}

/// Los dos tamaños en que el servidor arma el PDF.
enum FormatoPdf {
  ticket('Ticket'),
  a4('A4');

  const FormatoPdf(this.nombre);

  final String nombre;
}

/// La firma digital que ya está cargada. El archivo nunca vuelve del servidor.
class Certificado {
  final String? titular;
  final DateTime vence;
  final bool vencido;

  const Certificado({required this.vence, this.titular, this.vencido = false});
}

/// Los datos de SUNAT guardados. La clave SOL tampoco vuelve.
class ConfiguracionSunat {
  final String ruc;
  final String razonSocial;
  final String? nombreComercial;
  final String direccion;
  final String ubigeo;
  final String departamento;
  final String provincia;
  final String distrito;
  final String usuarioSol;
  final bool produccion;
  final Certificado certificado;

  const ConfiguracionSunat({
    required this.ruc,
    required this.razonSocial,
    required this.direccion,
    required this.ubigeo,
    required this.departamento,
    required this.provincia,
    required this.distrito,
    required this.usuarioSol,
    required this.certificado,
    this.nombreComercial,
    this.produccion = false,
  });
}

class ArchivoElegido {
  final String nombre;
  final Uint8List bytes;

  const ArchivoElegido(this.nombre, this.bytes);
}

/// Lo que el dueño envía al configurar. La clave y el certificado vacíos
/// significan "deja los que están".
class DatosSunat {
  // departamento, provincia y distrito los saca el servidor del ubigeo.
  final String ruc;
  final String razonSocial;
  final String nombreComercial;
  final String direccion;
  final String ubigeo;
  final String departamento;
  final String provincia;
  final String distrito;
  final String usuarioSol;
  final String claveSol;
  final bool produccion;
  final ArchivoElegido? certificado;

  const DatosSunat({
    required this.ruc,
    required this.razonSocial,
    required this.nombreComercial,
    required this.direccion,
    required this.ubigeo,
    required this.departamento,
    required this.provincia,
    required this.distrito,
    required this.usuarioSol,
    required this.claveSol,
    required this.produccion,
    this.certificado,
  });
}

/// Una numeración de comprobantes ("B001").
class Serie {
  /// "factura", "boleta", "nota_credito" o "nota_debito".
  final String tipo;
  final String serie;
  final int ultimoNumero;

  const Serie({
    required this.tipo,
    required this.serie,
    required this.ultimoNumero,
  });

  String get nombre => switch (tipo) {
    'factura' => 'Factura',
    'boleta' => 'Boleta',
    'nota_credito' => 'Nota de crédito',
    'nota_debito' => 'Nota de débito',
    _ => tipo,
  };
}

/// Un comprobante como se ve en la lista.
class ComprobanteResumen {
  final ComprobanteVenta datos;
  final DateTime fecha;
  final String cliente;

  /// DNI o RUC; null si la boleta no lo identifica.
  final String? documento;
  final double total;

  /// La venta que respalda; null en las notas.
  final int? ventaId;

  const ComprobanteResumen({
    required this.datos,
    required this.fecha,
    required this.cliente,
    required this.total,
    this.documento,
    this.ventaId,
  });
}

/// Un comprobante con sus líneas y totales.
class ComprobanteCompleto {
  final ComprobanteResumen resumen;
  final List<({String descripcion, double cantidad, double total})> lineas;
  final double gravadas;
  final double exoneradas;
  final double inafectas;
  final double igv;

  /// En las notas: el comprobante que modifican y por qué.
  final String? afecta;
  final String? motivo;

  const ComprobanteCompleto({
    required this.resumen,
    required this.lineas,
    required this.gravadas,
    required this.exoneradas,
    required this.inafectas,
    required this.igv,
    this.afecta,
    this.motivo,
  });
}

/// Un distrito del Perú con su código de ubigeo.
class Distrito {
  final String codigo;
  final String nombre;
  final String provincia;
  final String departamento;

  const Distrito({
    required this.codigo,
    required this.nombre,
    required this.provincia,
    required this.departamento,
  });
}
