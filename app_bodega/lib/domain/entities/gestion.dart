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

  /// Cuánto se pagó con cada método.
  final List<({String medio, double monto})> pagos;

  /// Si el dinero salió de la caja.
  final bool deCaja;

  /// Lo que falta que llegue; null: no se espera nada más.
  final List<LineaPorRecibir>? porRecibir;
  final EstadoCompra estado;

  /// Lo que el proveedor nunca trajo.
  final List<LineaPorRecibir> noLlego;

  /// Lo que llegó y todavía se le puede devolver al proveedor.
  final List<LineaDevolvible> devolvible;
  final DineroCompra? dinero;

  const Compra({
    required this.id,
    required this.fecha,
    required this.total,
    required this.lineas,
    this.proveedor,
    this.deuda,
    this.anulada,
    this.medio,
    this.pagos = const [],
    this.deCaja = false,
    this.porRecibir,
    this.estado = EstadoCompra.recibida,
    this.noLlego = const [],
    this.devolvible = const [],
    this.dinero,
  });

  int get productos => lineas.isEmpty
      ? (porRecibir?.length ?? noLlego.length)
      : lineas.length;
}

/// En qué va una compra.
enum EstadoCompra {
  porRecibir('por_recibir', 'Por recibir'),
  parcial('parcial', 'Llegó una parte'),
  recibida('recibida', 'Recibida'),
  incompleta('incompleta', 'Cerrada incompleta'),
  anulada('anulada', 'Anulada');

  const EstadoCompra(this.clave, this.nombre);

  /// Como lo llama la API.
  final String clave;
  final String nombre;
}

/// Qué pasó con el dinero de una compra.
class DineroCompra {
  final double pagado;
  final double debe;

  /// Lo que se le pagó por cosas que no trajo o se le devolvieron.
  final double porDevolverte;
  final double devuelto;

  const DineroCompra({
    required this.pagado,
    required this.debe,
    required this.porDevolverte,
    required this.devuelto,
  });
}

/// Algo que llegó en una compra y se le puede devolver al proveedor.
class LineaDevolvible {
  final int id;
  final String producto;
  final String presentacion;
  final double cantidad;

  const LineaDevolvible({
    required this.id,
    required this.producto,
    required this.presentacion,
    required this.cantidad,
  });
}

/// Algo comprado que todavía no llega.
class LineaPorRecibir {
  /// Con qué número la conoce el servidor.
  final int indice;
  final String producto;
  final String presentacion;

  /// Lo que se pidió y lo que todavía falta.
  final double pedido;
  final double cantidad;
  final double importe;

  const LineaPorRecibir({
    this.indice = 0,
    required this.producto,
    required this.presentacion,
    double? pedido,
    required this.cantidad,
    required this.importe,
  }) : pedido = pedido ?? cantidad;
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
