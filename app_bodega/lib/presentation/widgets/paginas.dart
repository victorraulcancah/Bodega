import 'package:flutter/material.dart';

import '../../core/cambios_en_vivo.dart';
import '../../core/network/api_exception.dart';
import '../../core/paginas.dart';
import 'estado_carga.dart';

/// Pide lo que sigue cuando se está llegando al final de la lista. Con [todo]
/// no espera al scroll: al buscar hace falta tener la lista completa.
class AlLlegarAlFinal extends StatefulWidget {
  final bool hayMas;
  final bool todo;
  final Future<void> Function() cargarMas;

  /// [pie] va al final de la lista: la espera o el botón de reintentar.
  final Widget Function(BuildContext context, Widget? pie) builder;

  const AlLlegarAlFinal({
    super.key,
    required this.hayMas,
    required this.cargarMas,
    required this.builder,
    this.todo = false,
  });

  @override
  State<AlLlegarAlFinal> createState() => _AlLlegarAlFinalState();
}

class _AlLlegarAlFinalState extends State<AlLlegarAlFinal> {
  bool _pidiendo = false;
  bool _fallo = false;

  Future<void> _pedir() async {
    if (!mounted || _pidiendo || !widget.hayMas) return;
    setState(() {
      _pidiendo = true;
      _fallo = false;
    });
    try {
      await widget.cargarMas();
    } on ApiException {
      _fallo = true;
    }
    if (mounted) setState(() => _pidiendo = false);
  }

  /// Después de dibujar: no se puede cambiar nada mientras se arma la pantalla.
  /// Un scroll deja varios pedidos en cola: tras un fallo no insisten, queda el
  /// botón.
  void _luego() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!_fallo) _pedir();
  });

  bool _mirar(ScrollMetrics medidas) {
    if (medidas.axis == Axis.vertical && medidas.extentAfter < 600) {
      _luego();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.todo && widget.hayMas) _luego();

    final pie = _fallo
        ? TextButton(
            onPressed: _pedir,
            child: const Text('No se pudo cargar más. Reintentar'),
          )
        : _pidiendo
        ? const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        : null;

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (aviso) => _mirar(aviso.metrics),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (aviso) => _mirar(aviso.metrics),
        child: widget.builder(context, pie),
      ),
    );
  }
}

/// Como DatosRemotos, para listas largas: trae una página y pide las demás a
/// medida que se baja.
class DatosPorPaginas<T> extends StatefulWidget {
  final Future<List<T>> Function(int pagina) pedir;

  /// Para no repetir filas si entre una página y otra se registró algo.
  final Object Function(T) id;

  /// Traerlo todo, sin esperar al scroll.
  final bool todo;

  final Widget Function(
    BuildContext context,
    List<T> datos,
    Future<void> Function() recargar,
    Widget? pie,
  )
  builder;

  const DatosPorPaginas({
    super.key,
    required this.pedir,
    required this.id,
    required this.builder,
    this.todo = false,
  });

  @override
  State<DatosPorPaginas<T>> createState() => _DatosPorPaginasState<T>();
}

class _DatosPorPaginasState<T> extends State<DatosPorPaginas<T>> {
  List<T>? _datos;
  String? _error;
  bool _cargando = true;
  bool _hayMas = false;
  int _paginas = 1;

  /// Solo vale la respuesta del último pedido.
  int _turno = 0;

  @override
  void initState() {
    super.initState();
    cambiosEnVivo.addListener(_alCambiar);
    _recargar();
  }

  @override
  void dispose() {
    cambiosEnVivo.removeListener(_alCambiar);
    super.dispose();
  }

  void _alCambiar() => _recargar(callado: true);

  List<T> _juntar(List<T> antes, List<T> nuevas) {
    final ya = {for (final fila in antes) widget.id(fila)};
    return [...antes, ...nuevas.where((fila) => ya.add(widget.id(fila)))];
  }

  /// Vuelve a pedir las páginas que ya se estaban viendo.
  Future<void> _recargar({bool callado = false}) async {
    final turno = ++_turno;
    if (!callado) {
      setState(() {
        _cargando = true;
        _error = null;
      });
    }
    try {
      var datos = <T>[];
      var hayMas = false;
      for (var pagina = 1; pagina <= _paginas; pagina++) {
        final filas = await widget.pedir(pagina);
        if (turno != _turno) return;
        datos = _juntar(datos, filas);
        hayMas = filas.length >= filasPorPagina;
        if (!hayMas) break;
      }
      _datos = datos;
      _hayMas = hayMas;
      _error = null;
    } on ApiException catch (e) {
      if (turno != _turno) return;
      if (!callado || _datos == null) _error = e.mensaje;
    }
    if (mounted) setState(() => _cargando = false);
  }

  Future<void> _cargarMas() async {
    final turno = _turno;
    final filas = await widget.pedir(_paginas + 1);
    // Mientras tanto se recargó: esta página ya no encaja.
    if (!mounted || turno != _turno) return;
    setState(() {
      _paginas++;
      _datos = _juntar(_datos ?? [], filas);
      _hayMas = filas.length >= filasPorPagina;
    });
  }

  @override
  Widget build(BuildContext context) {
    final datos = _datos;
    if (datos == null || _error != null) {
      return EstadoCarga(
        cargando: _cargando,
        error: _error,
        onReintentar: _recargar,
      );
    }
    return AlLlegarAlFinal(
      hayMas: _hayMas,
      todo: widget.todo,
      cargarMas: _cargarMas,
      builder: (context, pie) => widget.builder(context, datos, _recargar, pie),
    );
  }
}
