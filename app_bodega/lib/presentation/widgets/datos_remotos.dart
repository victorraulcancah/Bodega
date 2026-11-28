import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import 'estado_carga.dart';

/// Trae datos del servidor y los muestra; permite reintentar y volver a pedir
/// (por ejemplo, después de guardar algo).
class DatosRemotos<T> extends StatefulWidget {
  final Future<T> Function() cargar;
  final Widget Function(
    BuildContext context,
    T datos,
    Future<void> Function() recargar,
  )
  builder;

  const DatosRemotos({super.key, required this.cargar, required this.builder});

  @override
  State<DatosRemotos<T>> createState() => DatosRemotosState<T>();
}

class DatosRemotosState<T> extends State<DatosRemotos<T>> {
  T? _datos;
  String? _error;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    recargar();
  }

  Future<void> recargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      _datos = await widget.cargar();
    } on ApiException catch (e) {
      _error = e.mensaje;
    }
    if (mounted) setState(() => _cargando = false);
  }

  @override
  Widget build(BuildContext context) {
    final datos = _datos;
    // Mientras se recarga se sigue viendo lo anterior.
    if (datos == null || _error != null) {
      return EstadoCarga(
        cargando: _cargando,
        error: _error,
        onReintentar: recargar,
      );
    }
    return widget.builder(context, datos, recargar);
  }
}
