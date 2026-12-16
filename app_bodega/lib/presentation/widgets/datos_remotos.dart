import 'package:flutter/material.dart';

import '../../core/cambios_en_vivo.dart';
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

  /// Vuelve a pedir los datos cuando algo cambia en la bodega. Se apaga en los
  /// formularios, para no moverle nada a quien está escribiendo.
  final bool enVivo;

  const DatosRemotos({
    super.key,
    required this.cargar,
    required this.builder,
    this.enVivo = true,
  });

  @override
  State<DatosRemotos<T>> createState() => DatosRemotosState<T>();
}

class DatosRemotosState<T> extends State<DatosRemotos<T>> {
  T? _datos;
  String? _error;
  bool _cargando = true;

  /// Solo vale la respuesta del último pedido.
  int _turno = 0;

  @override
  void initState() {
    super.initState();
    if (widget.enVivo) cambiosEnVivo.addListener(_alCambiar);
    recargar();
  }

  @override
  void dispose() {
    cambiosEnVivo.removeListener(_alCambiar);
    super.dispose();
  }

  void _alCambiar() => _pedir(callado: true);

  Future<void> recargar() => _pedir();

  /// [callado]: lo pidió un aviso en vivo; si falla se sigue viendo lo que había.
  Future<void> _pedir({bool callado = false}) async {
    final turno = ++_turno;
    if (!callado) {
      setState(() {
        _cargando = true;
        _error = null;
      });
    }
    try {
      final datos = await widget.cargar();
      if (turno != _turno) return;
      _datos = datos;
      _error = null;
    } on ApiException catch (e) {
      if (turno != _turno) return;
      if (!callado || _datos == null) _error = e.mensaje;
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
