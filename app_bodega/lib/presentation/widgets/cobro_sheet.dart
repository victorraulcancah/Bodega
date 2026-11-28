import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/venta.dart';
import 'numeros.dart';

/// Los billetes con los que se suele pagar.
const _billetes = [10.0, 20.0, 50.0, 100.0, 200.0];

/// Hoja para cobrar con uno de los [medios] de la bodega (al menos uno).
/// Devuelve el [Pago], o null si se cierra.
Future<Pago?> pedirPago(
  BuildContext context, {
  required double total,
  required List<MedioPago> medios,
}) => showModalBottomSheet<Pago>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _CobroSheet(total: total, medios: medios),
);

class _CobroSheet extends StatefulWidget {
  final double total;
  final List<MedioPago> medios;

  const _CobroSheet({required this.total, required this.medios});

  @override
  State<_CobroSheet> createState() => _CobroSheetState();
}

class _CobroSheetState extends State<_CobroSheet> {
  /// Empieza en efectivo, que es lo más común.
  late MedioPago _medio = widget.medios.firstWhere(
    (m) => m.tipo == TipoPago.efectivo,
    orElse: () => widget.medios.first,
  );

  /// Empieza con el pago exacto.
  late final _recibido = TextEditingController(
    text: widget.total.toStringAsFixed(2),
  );
  final _cliente = TextEditingController();

  @override
  void dispose() {
    _recibido.dispose();
    _cliente.dispose();
    super.dispose();
  }

  Pago get _pago => switch (_medio.tipo) {
    TipoPago.efectivo => Pago(
      _medio,
      recibido: leerNumero(_recibido.text) ?? 0,
    ),
    TipoPago.credito => Pago(_medio, cliente: _cliente.text.trim()),
    TipoPago.digital => Pago(_medio),
  };

  /// Lo que falta para poder confirmar. El servidor lo vuelve a revisar.
  String? _problema(Pago pago) => switch (pago.medio.tipo) {
    TipoPago.efectivo when pago.recibido! < widget.total - 0.001 =>
      'Faltan ${formatMoney(widget.total - pago.recibido!)}.',
    TipoPago.credito when pago.cliente!.isEmpty =>
      'Escribe quién se lleva fiado.',
    _ => null,
  };

  Widget _billete(String texto, double monto) => ActionChip(
    label: Text(texto),
    onPressed: () => setState(() => _recibido.text = monto.toStringAsFixed(2)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pago = _pago;
    final problema = _problema(pago);
    final detalle = _medio.detalle;

    return Padding(
      // Sube con el teclado.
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
            Text('Cobrar', style: theme.textTheme.titleLarge),
            Text(
              formatMoney(widget.total),
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final medio in widget.medios)
                  ChoiceChip(
                    label: Text(medio.nombre),
                    selected: _medio.id == medio.id,
                    onSelected: (_) => setState(() => _medio = medio),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (detalle != null) ...[
              // El número de Yape o la cuenta, para dictarlo.
              Text(detalle, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
            ],
            ...switch (_medio.tipo) {
              TipoPago.efectivo => [
                TextField(
                  key: const Key('cobro-recibido'),
                  controller: _recibido,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  // Al tocarlo queda todo marcado: se escribe encima.
                  onTap: () => _recibido.selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: _recibido.text.length,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'El cliente paga con',
                    prefixText: 'S/ ',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    _billete('Exacto', widget.total),
                    for (final billete in _billetes)
                      if (billete > widget.total)
                        _billete('S/ ${billete.round()}', billete),
                  ],
                ),
                if (problema == null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Vuelto: ${formatMoney((pago.recibido! - widget.total).abs())}',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ],
              TipoPago.credito => [
                TextField(
                  key: const Key('cobro-cliente'),
                  controller: _cliente,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: '¿Quién se lleva fiado?',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
              ],
              TipoPago.digital => [
                Text(
                  'Confirma que el pago llegó antes de entregar.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            },
            if (problema != null) ...[
              const SizedBox(height: 8),
              Text(problema, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: problema == null
                  ? () => Navigator.pop(context, pago)
                  : null,
              child: const Text('Confirmar venta'),
            ),
          ],
        ),
      ),
    );
  }
}
