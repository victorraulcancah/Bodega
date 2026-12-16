import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/repositories/compras_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/aviso.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/dialogos.dart';

/// Lo comprado que todavía no llega. Al recibirlo sube el stock.
class RecepcionComprasPage extends StatefulWidget {
  final AppModulo modulo;
  final ComprasRepository compras;
  final bool puedeRecibir;

  /// null: no puede comprar.
  final Future<void> Function()? onRegistrar;

  const RecepcionComprasPage({
    super.key,
    required this.modulo,
    required this.compras,
    required this.puedeRecibir,
    this.onRegistrar,
  });

  @override
  State<RecepcionComprasPage> createState() => _RecepcionComprasPageState();
}

class _RecepcionComprasPageState extends State<RecepcionComprasPage> {
  /// Cambia para volver a pedir la lista.
  int _version = 0;

  Future<void> _recibir(Compra compra) async {
    final si = await confirmar(
      context,
      titulo: '¿Llegó todo?',
      mensaje: 'Lo de esta compra va a entrar a tu stock.',
      accion: 'Sí, recibir',
    );
    if (!si || !mounted) return;

    try {
      await widget.compras.recibir(compra.id);
      if (!mounted) return;
      avisar(context, 'Listo, la mercadería ya está en tu stock.');
    } on ApiException catch (e) {
      if (!mounted) return;
      avisar(context, e.mensaje);
    }
    if (mounted) setState(() => _version++);
  }

  Future<void> _registrar() async {
    await widget.onRegistrar!();
    if (mounted) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: widget.modulo.iconoActivo,
              title: widget.modulo.titulo,
            ),
            Expanded(
              child: DatosRemotos<List<Compra>>(
                key: ValueKey(_version),
                cargar: widget.compras.pendientes,
                builder: (context, compras, recargar) => RefreshIndicator(
                  onRefresh: recargar,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                    children: [
                      if (compras.isEmpty)
                        const AppEmptyState(
                          icon: Icons.move_to_inbox_outlined,
                          title: 'Nada por recibir',
                          message:
                              'Cuando registres una compra y marques '
                              '"Todavía no" ha llegado, aparece aquí.',
                        ),
                      for (final c in compras)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  c.proveedor ?? 'Sin proveedor',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  [
                                    DateFormat('dd/MM/yyyy').format(c.fecha),
                                    formatMoney(c.total),
                                    if (c.deuda != null) 'al crédito',
                                  ].join(' · '),
                                  style: theme.textTheme.bodySmall,
                                ),
                                const SizedBox(height: 8),
                                for (final l in c.porRecibir ?? const [])
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      '${formatQuantity(l.cantidad)} × '
                                      '${l.presentacion} · ${l.producto}',
                                    ),
                                  ),
                                if (widget.puedeRecibir) ...[
                                  const SizedBox(height: 8),
                                  FilledButton.icon(
                                    onPressed: () => _recibir(c),
                                    icon: const Icon(Icons.check),
                                    label: const Text('Ya llegó, recibir'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: widget.modulo,
          construidas: {
            if (widget.onRegistrar != null) 'Registrar compra': _registrar,
          },
        ),
      ],
    );
  }
}
