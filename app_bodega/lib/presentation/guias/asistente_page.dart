import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/repositories/asistente_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import 'guias.dart';

/// El chat de ayuda. Solo dibuja la conversación: qué se contesta y qué se
/// sugiere lo decide el servidor, y no hay IA de por medio.
///
/// Se cierra devolviendo la [Guia] con la que pidió "Muéstrame", el
/// [AppModulo] al que pidió ir, o null.
class AsistentePage extends StatefulWidget {
  final AsistenteRepository asistente;

  /// El módulo desde el que se abrió.
  final String pantalla;

  /// Los módulos a los que puede ir y las guías que se le pueden mostrar.
  final List<AppModulo> modulos;
  final List<Guia> guias;

  const AsistentePage({
    super.key,
    required this.asistente,
    required this.pantalla,
    required this.modulos,
    required this.guias,
  });

  @override
  State<AsistentePage> createState() => _AsistentePageState();
}

typedef _Mensaje = ({bool mio, RespuestaAsistente contenido});

class _AsistentePageState extends State<AsistentePage> {
  final _mensajes = <_Mensaje>[];
  final _texto = TextEditingController();
  bool _pensando = false;

  /// Lo que se intentó preguntar y no llegó, para reintentarlo.
  String? _fallida;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pedir('');
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  List<String> get _sugerencias {
    for (final m in _mensajes.reversed) {
      if (!m.mio && m.contenido.sugerencias.isNotEmpty) {
        return m.contenido.sugerencias;
      }
    }
    return const [];
  }

  Future<void> _pedir(String pregunta) async {
    var anterior = '';
    for (final m in _mensajes.reversed) {
      if (!m.mio) {
        anterior = m.contenido.texto;
        break;
      }
    }

    setState(() {
      _pensando = true;
      _error = null;
      _fallida = null;
    });
    try {
      final respuesta = await widget.asistente.preguntar(
        pregunta,
        anterior: anterior,
        pantalla: widget.pantalla,
      );
      if (!mounted) return;
      setState(() => _mensajes.add((mio: false, contenido: respuesta)));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _fallida = pregunta;
        // Un servidor que todavía no se actualizó no conoce el asistente.
        _error = e.estado == 404
            ? 'El asistente estará listo cuando se actualice el servidor.'
            : e.mensaje;
      });
    } finally {
      if (mounted) setState(() => _pensando = false);
    }
  }

  void _preguntar(String pregunta) {
    final limpia = pregunta.trim();
    if (limpia.isEmpty || _pensando) return;
    _texto.clear();
    setState(
      () => _mensajes.add((
        mio: true,
        contenido: RespuestaAsistente(texto: limpia),
      )),
    );
    _pedir(limpia);
  }

  AppModulo? _modulo(String? slug) {
    for (final m in widget.modulos) {
      if (m.slug == slug) return m;
    }
    return null;
  }

  Guia? _guia(String? titulo) {
    for (final g in widget.guias) {
      if (g.titulo == titulo) return g;
    }
    return null;
  }

  Widget _burbuja(_Mensaje mensaje) {
    final colores = Theme.of(context).colorScheme;
    final r = mensaje.contenido;
    final modulo = _modulo(r.ir);
    final guia = _guia(r.muestrame);
    const radio = Radius.circular(18);
    const punta = Radius.circular(4);

    return Align(
      alignment: mensaje.mio ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(
          bottom: 10,
          left: mensaje.mio ? 48 : 0,
          right: mensaje.mio ? 0 : 24,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: mensaje.mio ? colores.primary : colores.surfaceContainerHigh,
          borderRadius: BorderRadius.only(
            topLeft: radio,
            topRight: radio,
            bottomLeft: mensaje.mio ? radio : punta,
            bottomRight: mensaje.mio ? punta : radio,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _TextoRico(
              r.texto,
              color: mensaje.mio ? colores.onPrimary : colores.onSurface,
            ),
            if (guia != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, guia),
                  icon: const Icon(Icons.touch_app),
                  label: const Text('Muéstrame'),
                ),
              ),
            if (modulo != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: TextButton.icon(
                  onPressed: () => Navigator.pop(context, modulo),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text('Ir a ${modulo.titulo}'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    // Lo más nuevo abajo: la lista va al revés y así no hay que desplazarla.
    final burbujas = [
      if (_pensando)
        const Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
        ),
      if (_error case final error?)
        Align(
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(error, style: TextStyle(color: colores.error)),
              TextButton.icon(
                onPressed: () => _pedir(_fallida ?? ''),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      for (final m in _mensajes.reversed) _burbuja(m),
    ];
    final sugerencias = _pensando ? const <String>[] : _sugerencias;

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.support_agent,
            title: 'Asistente',
            trailing: IconButton(
              tooltip: 'Cerrar',
              color: Colors.white,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: ListView(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              children: burbujas,
            ),
          ),
          if (sugerencias.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.34,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in sugerencias)
                        ActionChip(
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          labelPadding: const EdgeInsets.only(right: 4),
                          avatar: Icon(
                            Icons.auto_awesome,
                            size: 15,
                            color: colores.primary,
                          ),
                          label: Text(s),
                          labelStyle: TextStyle(
                            fontSize: 13,
                            color: colores.primary,
                            fontWeight: FontWeight.w600,
                          ),
                          backgroundColor: colores.primary.withValues(
                            alpha: 0.08,
                          ),
                          side: BorderSide(
                            color: colores.primary.withValues(alpha: 0.35),
                          ),
                          shape: const StadiumBorder(),
                          onPressed: () => _preguntar(s),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('asistente-texto'),
                      controller: _texto,
                      textInputAction: TextInputAction.send,
                      textCapitalization: TextCapitalization.sentences,
                      onSubmitted: _preguntar,
                      decoration: const InputDecoration(
                        hintText: 'Pregunta algo…',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Enviar',
                    iconSize: 22,
                    padding: const EdgeInsets.all(12),
                    onPressed: _pensando ? null : () => _preguntar(_texto.text),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// El texto de una respuesta: respeta los saltos de línea y las **negritas**.
class _TextoRico extends StatelessWidget {
  final String texto;
  final Color color;

  const _TextoRico(this.texto, {required this.color});

  List<InlineSpan> _trozos(String linea) {
    final partes = linea.split('**');
    return [
      for (final (i, parte) in partes.indexed)
        if (parte.isNotEmpty)
          TextSpan(
            text: parte,
            style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w800) : null,
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final lineas = [
      for (final l in texto.split('\n'))
        l.startsWith('- ') ? '•  ${l.substring(2)}' : l,
    ];

    return Text.rich(
      TextSpan(
        children: [
          for (final (i, linea) in lineas.indexed) ...[
            if (i > 0) const TextSpan(text: '\n'),
            ..._trozos(linea),
          ],
        ],
      ),
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: color, height: 1.4),
    );
  }
}
