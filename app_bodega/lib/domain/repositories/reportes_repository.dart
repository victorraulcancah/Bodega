import '../entities/gestion.dart';
import '../entities/resumen_dashboard.dart';

abstract class ReportesRepository {
  Future<ResumenDashboard> inicio();

  Future<Ganancias> ganancias(DateTime desde, DateTime hasta);
}
