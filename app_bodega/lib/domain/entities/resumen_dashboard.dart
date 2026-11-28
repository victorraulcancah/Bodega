/// Las cifras del Inicio. null: el rol no las ve (o, en caja, está cerrada).
class ResumenDashboard {
  final double? ventasHoy;
  final double? comprasHoy;
  final double? gananciaHoy;
  final double? enCaja;
  final double? porCobrar;
  final double? porPagar;

  /// Los últimos siete días, del más antiguo a hoy.
  final List<({DateTime fecha, double total})> semana;

  final List<({String label, double value})> masVendidos;

  const ResumenDashboard({
    this.ventasHoy,
    this.comprasHoy,
    this.gananciaHoy,
    this.enCaja,
    this.porCobrar,
    this.porPagar,
    this.semana = const [],
    this.masVendidos = const [],
  });

  bool get hayVentasEnLaSemana => semana.any((d) => d.total > 0);
}
