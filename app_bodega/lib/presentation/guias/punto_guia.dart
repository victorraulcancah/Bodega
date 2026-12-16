import 'package:flutter/material.dart';

/// Marca algo de la pantalla para que una guía lo pueda iluminar.
class PuntoGuia extends StatefulWidget {
  final String id;
  final Widget child;

  const PuntoGuia({super.key, required this.id, required this.child});

  static final _puestos = <String, List<BuildContext>>{};

  /// Dónde está [id] si se puede tocar ahora: a la vista y sin otra pantalla
  /// u hoja encima.
  static BuildContext? buscar(String id) {
    for (final contexto in _puestos[id]?.reversed ?? const <BuildContext>[]) {
      if (!contexto.mounted) continue;
      if (!(ModalRoute.of(contexto)?.isCurrent ?? true)) continue;
      final caja = contexto.findRenderObject();
      if (caja is RenderBox && caja.attached && caja.hasSize) return contexto;
    }
    return null;
  }

  @override
  State<PuntoGuia> createState() => _PuntoGuiaState();
}

class _PuntoGuiaState extends State<PuntoGuia> {
  @override
  void initState() {
    super.initState();
    _poner(widget.id);
  }

  @override
  void didUpdateWidget(PuntoGuia anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.id != widget.id) {
      _quitar(anterior.id);
      _poner(widget.id);
    }
  }

  @override
  void dispose() {
    _quitar(widget.id);
    super.dispose();
  }

  void _poner(String id) =>
      PuntoGuia._puestos.putIfAbsent(id, () => []).add(context);

  void _quitar(String id) {
    final lista = PuntoGuia._puestos[id];
    lista?.remove(context);
    if (lista != null && lista.isEmpty) PuntoGuia._puestos.remove(id);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
