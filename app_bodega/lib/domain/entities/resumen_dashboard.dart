/// Las cifras del Dashboard. Sin datos todo está en cero; cuando la app se
/// conecte con la API, solo hay que construir este objeto con la respuesta.
class ResumenDashboard {
  final double ventasHoy;
  final double comprasHoy;
  final double gananciaHoy;
  final double enCaja;
  final double porCobrar;
  final double porPagar;

  /// Ventas de lunes a domingo (7 valores) de esta semana y de la anterior.
  final List<double> ventasSemana;
  final List<double> ventasSemanaAnterior;

  final List<({String label, double value})> masVendidos;

  const ResumenDashboard({
    this.ventasHoy = 0,
    this.comprasHoy = 0,
    this.gananciaHoy = 0,
    this.enCaja = 0,
    this.porCobrar = 0,
    this.porPagar = 0,
    this.ventasSemana = const [0, 0, 0, 0, 0, 0, 0],
    this.ventasSemanaAnterior = const [0, 0, 0, 0, 0, 0, 0],
    this.masVendidos = const [],
  });

  bool get hayVentasEnLaSemana =>
      [...ventasSemana, ...ventasSemanaAnterior].any((monto) => monto > 0);
}
