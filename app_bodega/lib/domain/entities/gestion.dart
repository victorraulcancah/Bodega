/// Compras, clientes, proveedores, cuentas y reportes, como los entrega el
/// servidor.
library;

import 'producto.dart';

/// Quién anuló algo, cuándo y por qué.
class Anulacion {
  final DateTime fecha;
  final String motivo;
  final String? por;

  const Anulacion({required this.fecha, required this.motivo, this.por});
}

/// Lo que falta pagar de una compra al crédito.
class DeudaCompra {
  final double monto;
  final double pagado;
  final DateTime? vence;

  const DeudaCompra({required this.monto, required this.pagado, this.vence});

  double get saldo => monto - pagado;
}

class Compra {
  final int id;
  final DateTime fecha;
  final double total;
  final List<Movimiento> lineas;
  final String? proveedor;

  /// null: se pagó al contado.
  final DeudaCompra? deuda;
  final Anulacion? anulada;

  /// Con qué se pagó al contado; null: al crédito o sin anotar.
  final String? medio;

  /// Si el dinero salió de la caja.
  final bool deCaja;

  /// Lo que falta que llegue; null: ya está en el almacén.
  final List<LineaPorRecibir>? porRecibir;

  const Compra({
    required this.id,
    required this.fecha,
    required this.total,
    required this.lineas,
    this.proveedor,
    this.deuda,
    this.anulada,
    this.medio,
    this.deCaja = false,
    this.porRecibir,
  });

  int get productos => porRecibir?.length ?? lineas.length;
}

/// Algo comprado que todavía no llega.
class LineaPorRecibir {
  final String producto;
  final String presentacion;
  final double cantidad;
  final double importe;

  const LineaPorRecibir({
    required this.producto,
    required this.presentacion,
    required this.cantidad,
    required this.importe,
  });
}

enum TipoContacto {
  cliente('Cliente', 'clientes'),
  proveedor('Proveedor', 'proveedores');

  const TipoContacto(this.nombre, this.ruta);

  final String nombre;

  /// El nombre de su módulo y de su ruta en la API.
  final String ruta;
}

/// Un cliente o proveedor.
class Contacto {
  final int id;
  final String nombre;

  /// DNI o RUC.
  final String? documento;
  final String? telefono;
  final String? direccion;

  const Contacto({
    required this.id,
    required this.nombre,
    this.documento,
    this.telefono,
    this.direccion,
  });
}

enum TipoCuenta {
  /// Lo que deben los clientes.
  cobrar('cuentas-por-cobrar', 'cobros', 'cobro'),

  /// Lo que la bodega debe.
  pagar('cuentas-por-pagar', 'pagos', 'pago');

  const TipoCuenta(this.ruta, this.rutaAbono, this.abono);

  final String ruta;
  final String rutaAbono;

  /// Cómo se llama lo que se abona.
  final String abono;
}

class Abono {
  final int id;
  final double monto;
  final String medio;
  final DateTime fecha;
  final int? medioId;

  /// Si ese dinero pasó por la caja en efectivo.
  final bool enEfectivo;

  /// Si se anotó en el turno de caja que está abierto.
  final bool delTurno;

  /// No trajo dinero: salió de un anticipo. No se edita, solo se anula.
  final bool deAnticipo;

  const Abono({
    this.deAnticipo = false,
    required this.id,
    required this.monto,
    required this.medio,
    required this.fecha,
    this.medioId,
    this.enEfectivo = false,
    this.delTurno = true,
  });
}

/// Una venta fiada o una deuda con saldo.
class DocumentoCuenta {
  final int id;
  final String concepto;
  final DateTime fecha;
  final DateTime? vence;

  /// Una deuda anotada a mano: se puede borrar.
  final bool manual;
  final double total;
  final double saldo;
  final List<Abono> abonos;

  const DocumentoCuenta({
    required this.id,
    required this.concepto,
    required this.fecha,
    required this.total,
    required this.saldo,
    this.vence,
    this.manual = false,
    this.abonos = const [],
  });
}

/// Lo que se le debe a una persona, o lo que ella debe.
class CuentaPersona {
  /// null en un fiado antiguo sin cliente.
  final int? contactoId;
  final String nombre;
  final String? telefono;
  final double saldo;
  final List<DocumentoCuenta> documentos;

  const CuentaPersona({
    required this.contactoId,
    required this.nombre,
    required this.saldo,
    required this.documentos,
    this.telefono,
  });
}

class Cuentas {
  final double total;
  final List<CuentaPersona> personas;

  /// Clientes que dejaron plata por adelantado.
  final List<SaldoAFavor> aFavor;

  const Cuentas({
    required this.total,
    required this.personas,
    this.aFavor = const [],
  });

  CuentaPersona? de(int? contactoId) {
    for (final persona in personas) {
      if (persona.contactoId == contactoId) return persona;
    }
    return null;
  }
}

typedef VentaDia = ({DateTime fecha, double total, double ganancia});

typedef ProductoVendido = ({
  String producto,
  UnidadBase unidad,
  double unidades,
  double importe,
  double ganancia,
});

class Ganancias {
  final int cantidad;
  final double total;
  final double costo;
  final double ganancia;
  final List<VentaDia> porDia;
  final List<ProductoVendido> porProducto;

  const Ganancias({
    required this.cantidad,
    required this.total,
    required this.costo,
    required this.ganancia,
    required this.porDia,
    required this.porProducto,
  });
}

class ResumenAlmacen {
  final int productos;
  final int sinStock;

  /// A costo; null: sin permiso de verlo.
  final double? valor;

  const ResumenAlmacen({
    required this.productos,
    required this.sinStock,
    this.valor,
  });
}

typedef SaldoAFavor = ({int contactoId, String nombre, double saldo});

/// Una línea del estado de cuenta. Saldo negativo: a favor del cliente.
typedef MovimientoCuenta = ({
  DateTime fecha,
  String concepto,
  double cargo,
  double abono,
  double saldo,
});

class EstadoCuenta {
  final double deuda;
  final double aFavor;

  /// null: sin tope.
  final double? limiteCredito;
  final double? disponible;

  /// Del más viejo al último.
  final List<MovimientoCuenta> movimientos;

  const EstadoCuenta({
    required this.deuda,
    required this.aFavor,
    required this.movimientos,
    this.limiteCredito,
    this.disponible,
  });
}
