/// Lo que se sabe de un DNI o un RUC. De un DNI solo llega el nombre.
class DatosDocumento {
  final String nombre;
  final String? nombreComercial;
  final String? direccion;
  final String? estado;
  final String? condicion;
  final String? ubigeo;
  final String? departamento;
  final String? provincia;
  final String? distrito;

  const DatosDocumento({
    required this.nombre,
    this.nombreComercial,
    this.direccion,
    this.estado,
    this.condicion,
    this.ubigeo,
    this.departamento,
    this.provincia,
    this.distrito,
  });

  /// "ACTIVO · HABIDO"; null en un DNI.
  String? get situacion {
    final partes = [estado, condicion].whereType<String>().join(' · ');
    return partes.isEmpty ? null : partes;
  }
}

abstract interface class ConsultaRepository {
  /// [numero] es un DNI (8 dígitos) o un RUC (11).
  Future<DatosDocumento> consultar(String numero);
}
