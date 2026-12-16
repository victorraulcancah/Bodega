import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'guias.dart';
import 'punto_guia.dart';

/// La guía que se está mostrando sobre la app y por qué paso va.
class Recorrido extends ChangeNotifier {
  Guia? _guia;
  int _paso = 0;
  bool _terminado = false;

  Guia? get guia => _guia;
  int get paso => _paso;
  bool get terminado => _terminado;

  void iniciar(Guia guia) {
    _guia = guia;
    _paso = 0;
    _terminado = false;
    notifyListeners();
  }

  void ir(int paso) {
    _paso = paso;
    notifyListeners();
  }

  void salir() {
    if (_guia == null) return;
    _guia = null;
    notifyListeners();
  }

  /// Lo llama la pantalla cuando algo quedó hecho ("producto-guardado").
  void hecho(String que) {
    if (_guia?.alTerminar != que) return;
    _terminado = true;
    notifyListeners();
  }
}

class RecorridoScope extends InheritedWidget {
  final Recorrido recorrido;

  const RecorridoScope({
    super.key,
    required this.recorrido,
    required super.child,
  });

  static Recorrido? de(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RecorridoScope>()?.recorrido;

  @override
  bool updateShouldNotify(RecorridoScope anterior) =>
      recorrido != anterior.recorrido;
}

/// Va por encima del navegador: oscurece la app menos lo que hay que tocar.
/// Mientras hay otra cosa abierta (una lista para elegir) se quita de en medio.
class CapaRecorrido extends StatefulWidget {
  final Recorrido recorrido;
  final Widget child;

  const CapaRecorrido({
    super.key,
    required this.recorrido,
    required this.child,
  });

  @override
  State<CapaRecorrido> createState() => _CapaRecorridoState();
}

class _CapaRecorridoState extends State<CapaRecorrido> {
  Rect? _foco;
  bool _vigilando = false;

  /// El paso cuyo punto ya se trajo a la vista.
  int? _acomodado;

  Recorrido get _r => widget.recorrido;

  @override
  void initState() {
    super.initState();
    _r.addListener(_alCambiar);
  }

  @override
  void dispose() {
    _r.removeListener(_alCambiar);
    super.dispose();
  }

  void _alCambiar() {
    if (_r.guia == null || _r.paso == 0) _acomodado = null;
    setState(() {});
    _vigilar();
  }

  /// Revisa dónde está el punto después de cada cuadro que la app dibuje; no
  /// pide cuadros por su cuenta.
  void _vigilar() {
    if (_vigilando || _r.guia == null) return;
    _vigilando = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _vigilando = false;
      if (!mounted || _r.guia == null) return;
      _revisar();
      _vigilar();
    });
  }

  void _revisar() {
    final guia = _r.guia!;
    if (_r.terminado) {
      if (_foco != null) setState(() => _foco = null);
      return;
    }

    final pasos = guia.pasos;
    final actual = _r.paso;

    // Si ya tocó y apareció lo del paso siguiente, se avanza.
    if (pasos[actual].alTocar &&
        actual + 1 < pasos.length &&
        PuntoGuia.buscar(pasos[actual + 1].punto) != null) {
      _r.ir(actual + 1);
      return;
    }

    final contexto = PuntoGuia.buscar(pasos[actual].punto);
    if (contexto == null) {
      // Cerró el menú o la pantalla a la mitad: se vuelve a empezar de ahí.
      if (actual > 0 && PuntoGuia.buscar(pasos.first.punto) != null) {
        _r.ir(0);
      }
      if (_foco != null) setState(() => _foco = null);
      return;
    }

    if (_acomodado != actual) {
      _acomodado = actual;
      if (Scrollable.maybeOf(contexto) != null) {
        Scrollable.ensureVisible(
          contexto,
          alignment: 0.35,
          duration: const Duration(milliseconds: 250),
        );
      }
    }

    final caja = contexto.findRenderObject()! as RenderBox;
    final foco = (caja.localToGlobal(Offset.zero) & caja.size).inflate(6);
    if (foco != _foco) setState(() => _foco = foco);
  }

  void _mover(int paso) {
    FocusManager.instance.primaryFocus?.unfocus();
    _r.ir(paso);
  }

  @override
  Widget build(BuildContext context) {
    final guia = _r.guia;
    final foco = _foco;

    return Stack(
      children: [
        widget.child,
        if (guia != null && _r.terminado)
          Positioned.fill(
            child: Material(
              color: Colors.black54,
              child: Center(child: _despedida(context, guia)),
            ),
          )
        else if (guia != null && foco != null)
          Positioned.fill(child: _senalar(context, guia, foco)),
      ],
    );
  }

  Widget _senalar(BuildContext context, Guia guia, Rect foco) {
    const sombra = Color(0x99000000);
    final media = MediaQuery.of(context);
    final alto = media.size.height - media.viewInsets.bottom;
    final abajo = foco.center.dy < alto / 2;

    Widget tapa({
      double? left,
      double? top,
      double? right,
      double? bottom,
      double? width,
      double? height,
    }) => Positioned(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      width: width,
      height: height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: const ColoredBox(color: sombra),
      ),
    );

    final arriba = foco.top.clamp(0.0, media.size.height);
    final fin = foco.bottom.clamp(arriba, media.size.height);
    final izq = foco.left.clamp(0.0, media.size.width);
    final der = foco.right.clamp(izq, media.size.width);

    return Stack(
      children: [
        tapa(left: 0, right: 0, top: 0, height: arriba),
        tapa(left: 0, right: 0, top: fin, bottom: 0),
        tapa(left: 0, width: izq, top: arriba, height: fin - arriba),
        tapa(left: der, right: 0, top: arriba, height: fin - arriba),
        Positioned.fromRect(
          rect: foco,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFFAC775), width: 3),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: abajo ? fin + 12 : null,
          bottom: abajo ? null : media.size.height - arriba + 12,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _tarjeta(context, guia),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tarjeta(BuildContext context, Guia guia) {
    final theme = Theme.of(context);
    final paso = guia.pasos[_r.paso];
    final atras = _r.paso > 0 && !guia.pasos[_r.paso - 1].alTocar;

    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(18),
      color: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Paso ${_r.paso + 1} de ${guia.pasos.length}',
              style: theme.textTheme.labelSmall,
            ),
            const SizedBox(height: 2),
            Text(
              paso.titulo,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            if (paso.detalle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(paso.detalle!, style: theme.textTheme.bodyMedium),
              ),
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  onPressed: _r.salir,
                  child: const Text('Salir de la guía'),
                ),
                if (atras)
                  TextButton(
                    onPressed: () => _mover(_r.paso - 1),
                    child: const Text('Atrás'),
                  ),
                if (!paso.alTocar)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: () => _mover(_r.paso + 1),
                    child: const Text('Siguiente'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _despedida(BuildContext context, Guia guia) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Material(
        borderRadius: BorderRadius.circular(22),
        color: theme.colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_circle,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                '¡Listo!',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(guia.despedida, textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(160, 46)),
                onPressed: _r.salir,
                child: const Text('Entendido'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
