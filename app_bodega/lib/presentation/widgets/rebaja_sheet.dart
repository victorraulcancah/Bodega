import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/lineas.dart';
import 'numeros.dart';

enum _Modo { sin, monto, porcentaje, regalo }

/// Hoja para rebajar un producto del carrito, o toda la venta: un descuento en
/// soles o en porcentaje y, con [conRegalo], regalarlo.
///
/// Devuelve lo elegido ([Rebaja.ninguna] si se quita) o null si se cierra. Con
/// [valorLista] avisa cuánto quedaría.
Future<Rebaja?> pedirRebaja(
  BuildContext context, {
  required String titulo,
  required String detalle,
  bool conRegalo = true,
  Rebaja actual = Rebaja.ninguna,
  double? valorLista,
}) => showModalBottomSheet<Rebaja>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _HojaRebaja(
    titulo: titulo,
    detalle: detalle,
    conRegalo: conRegalo,
    actual: actual,
    valorLista: valorLista,
  ),
);

class _HojaRebaja extends StatefulWidget {
  final String titulo;
  final String detalle;
  final bool conRegalo;
  final Rebaja actual;
  final double? valorLista;

  const _HojaRebaja({
    required this.titulo,
    required this.detalle,
    required this.conRegalo,
    required this.actual,
    required this.valorLista,
  });

  @override
  State<_HojaRebaja> createState() => _HojaRebajaState();
}

class _HojaRebajaState extends State<_HojaRebaja> {
  late _Modo _modo = switch (widget.actual) {
    Rebaja(regalo: true) => _Modo.regalo,
    Rebaja(descuento: final d?) when d.tipo == TipoDescuento.monto =>
      _Modo.monto,
    Rebaja(descuento: _?) => _Modo.porcentaje,
    _ => _Modo.sin,
  };

  late final _valor = TextEditingController(
    text: widget.actual.descuento == null
        ? ''
        : widget.actual.descuento!.valor.toString().replaceFirst(
            RegExp(r'\.0$'),
            '',
          ),
  );

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  double? get _escrito => leerNumero(_valor.text);

  bool get _conValor => _modo == _Modo.monto || _modo == _Modo.porcentaje;

  /// Lo que se rebaja, en soles, si ya se puede saber.
  double? get _rebaja {
    final valor = _escrito;
    final lista = widget.valorLista;
    if (valor == null || lista == null) return null;

    return _modo == _Modo.porcentaje ? lista * valor / 100 : valor;
  }

  /// Por qué todavía no se puede aplicar.
  String? get _problema {
    if (!_conValor) return null;

    final valor = _escrito;
    if (valor == null || valor <= 0) return 'Escribe cuánto.';
    if (_modo == _Modo.porcentaje && valor >= 100) {
      return 'El porcentaje debe ser menos de 100. Para no cobrar, usa regalo.';
    }
    final rebaja = _rebaja;
    final lista = widget.valorLista;
    if (rebaja != null && lista != null && rebaja >= lista - 0.001) {
      return 'El descuento debe ser menor que ${formatMoney(lista)}.';
    }
    return null;
  }

  Rebaja get _resultado => switch (_modo) {
    _Modo.sin => Rebaja.ninguna,
    _Modo.regalo => const Rebaja(regalo: true),
    _Modo.monto => Rebaja(descuento: Descuento(TipoDescuento.monto, _escrito!)),
    _Modo.porcentaje => Rebaja(
      descuento: Descuento(TipoDescuento.porcentaje, _escrito!),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final problema = _problema;
    final rebaja = _rebaja;
    final lista = widget.valorLista;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.titulo, style: theme.textTheme.titleLarge),
            Text(
              widget.detalle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final (modo, texto) in <(_Modo, String)>[
                  (_Modo.sin, 'Sin descuento'),
                  (_Modo.monto, 'En soles (S/)'),
                  (_Modo.porcentaje, 'En porcentaje (%)'),
                  if (widget.conRegalo) (_Modo.regalo, 'Regalo'),
                ])
                  ChoiceChip(
                    label: Text(texto),
                    selected: _modo == modo,
                    onSelected: (_) => setState(() => _modo = modo),
                  ),
              ],
            ),
            if (_conValor) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('rebaja-valor'),
                controller: _valor,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: soloDecimal,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: _modo == _Modo.monto
                      ? 'Cuánto se rebaja'
                      : 'Qué porcentaje',
                  prefixText: _modo == _Modo.monto ? 'S/ ' : null,
                  suffixText: _modo == _Modo.porcentaje ? '%' : null,
                ),
              ),
            ],
            if (_modo == _Modo.regalo)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Se entrega sin cobrar. Sale del stock y se declara a SUNAT '
                  'como bonificación.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            if (problema != null && _escrito != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  problema,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              )
            else if (_conValor && rebaja != null && lista != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Quedaría en ${formatMoney(lista - rebaja)}.',
                  style: theme.textTheme.titleSmall,
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: problema == null
                  ? () => Navigator.pop(context, _resultado)
                  : null,
              child: Text(_modo == _Modo.sin ? 'Quitar descuento' : 'Aplicar'),
            ),
          ],
        ),
      ),
    );
  }
}
