import 'package:flutter/material.dart';

import 'consultas.dart';
import 'guias.dart';

/// Abre el centro de ayuda. Devuelve la [Guia] con la que pidió "Muéstrame" o
/// la [TipoConsulta] que tocó; null si lo cerró.
Future<Object?> abrirCentroAyuda(
  BuildContext context, {
  required List<Guia> guias,
  required List<TipoConsulta> consultas,
  required String moduloActual,
}) => showModalBottomSheet<Object>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _CentroAyuda(
    guias: guias,
    consultas: consultas,
    moduloActual: moduloActual,
  ),
);

class _CentroAyuda extends StatefulWidget {
  final List<Guia> guias;
  final List<TipoConsulta> consultas;
  final String moduloActual;

  const _CentroAyuda({
    required this.guias,
    required this.consultas,
    required this.moduloActual,
  });

  @override
  State<_CentroAyuda> createState() => _CentroAyudaState();
}

class _CentroAyudaState extends State<_CentroAyuda> {
  String _texto = '';
  Guia? _abierta;
  late bool _consultando = widget.guias.isEmpty;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.85,
    ),
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: switch (_abierta) {
        final guia? => _pasos(context, guia),
        null => _lista(context),
      },
    ),
  );

  Widget _opcion(
    BuildContext context,
    IconData icono,
    String texto,
    VoidCallback alTocar,
  ) {
    final colores = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colores.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(icono, color: colores.onPrimaryContainer),
          title: Text(
            texto,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: colores.onPrimaryContainer,
            ),
          ),
          trailing: Icon(
            Icons.chevron_right,
            color: colores.onPrimaryContainer,
          ),
          onTap: alTocar,
        ),
      ),
    );
  }

  List<Widget> _guias(BuildContext context) {
    final halladas = [
      for (final g in widget.guias)
        if (_texto.trim().isEmpty || g.coincide(_texto)) g,
    ];
    final aqui = [
      for (final g in halladas)
        if (g.modulo == widget.moduloActual) g,
    ];
    final otras = [
      for (final g in halladas)
        if (g.modulo != widget.moduloActual) g,
    ];

    List<Widget> grupo(String titulo, List<Guia> guias) => [
      Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(titulo, style: Theme.of(context).textTheme.labelMedium),
      ),
      for (final g in guias)
        _opcion(context, g.icono, g.titulo, () => setState(() => _abierta = g)),
    ];

    return [
      if (aqui.isNotEmpty) ...grupo('En esta pantalla', aqui),
      if (otras.isNotEmpty)
        ...grupo(aqui.isEmpty ? 'Guías' : 'Otras guías', otras),
      if (halladas.isEmpty) _nada('Todavía no hay una guía para eso.'),
    ];
  }

  List<Widget> _consultas(BuildContext context) {
    final halladas = [
      for (final c in widget.consultas)
        if (_texto.trim().isEmpty ||
            Guia.coincideTexto(_texto, '${c.pregunta} ${c.palabras}'))
          c,
    ];

    return [
      const SizedBox(height: 16),
      for (final c in halladas)
        _opcion(context, c.icono, c.pregunta, () => Navigator.pop(context, c)),
      if (halladas.isEmpty) _nada('Todavía no hay una consulta para eso.'),
    ];
  }

  Widget _nada(String texto) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Text(texto, textAlign: TextAlign.center),
  );

  Widget _lista(BuildContext context) {
    final theme = Theme.of(context);
    final hayDos = widget.guias.isNotEmpty && widget.consultas.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Centro de ayuda',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        if (hayDos) ...[
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Cómo se hace')),
              ButtonSegment(value: true, label: Text('Consultar')),
            ],
            selected: {_consultando},
            onSelectionChanged: (s) => setState(() => _consultando = s.single),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          key: const Key('ayuda-buscar'),
          onChanged: (v) => setState(() => _texto = v),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: _consultando
                ? '¿Qué quieres saber?'
                : '¿Qué quieres hacer?',
          ),
        ),
        ...(_consultando ? _consultas(context) : _guias(context)),
      ],
    );
  }

  Widget _pasos(BuildContext context, Guia guia) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Volver',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => setState(() => _abierta = null),
            ),
            Expanded(
              child: Text(
                guia.titulo,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final (i, paso) in guia.pasos.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  foregroundColor: theme.colorScheme.onPrimaryContainer,
                  child: Text(
                    '${i + 1}',
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                        paso.titulo,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (paso.detalle != null)
                        Text(paso.detalle!, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, guia),
          icon: const Icon(Icons.touch_app),
          label: const Text('Muéstrame'),
        ),
      ],
    );
  }
}
