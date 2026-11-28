import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/caja.dart';
import '../../domain/repositories/caja_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/aviso.dart';
import '../widgets/caja_formularios.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/dialogos.dart';
import '../widgets/estado_carga.dart';
import '../widgets/resumen_caja.dart';
import 'caja_detalle_page.dart';

/// La caja: abrirla, anotar ingresos y egresos, y cerrarla contando.
class CajaPage extends StatefulWidget {
  final AppModulo modulo;
  final CajaRepository caja;

  /// Abrir y cerrar.
  final bool puedeAbrir;

  /// Registrar ingresos y egresos.
  final bool puedeMover;

  const CajaPage({
    super.key,
    required this.modulo,
    required this.caja,
    required this.puedeAbrir,
    required this.puedeMover,
  });

  @override
  State<CajaPage> createState() => _CajaPageState();
}

class _CajaPageState extends State<CajaPage> {
  CajaRepository get _caja => widget.caja;

  @override
  void initState() {
    super.initState();
    // Pudo cambiar desde otro teléfono. Después de este cuadro: avisa a quien
    // ya la está mirando.
    WidgetsBinding.instance.addPostFrameCallback((_) => _caja.cargar());
  }

  Future<void> _abrir() async {
    if (_caja.actual != null) {
      return avisar(context, 'La caja ya está abierta.');
    }
    final listo = await pedirApertura(context, _caja);
    if (listo == true && mounted) avisar(context, 'Caja abierta.');
  }

  Future<void> _mover(TipoCaja tipo) async {
    final abierta = _caja.actual;
    if (abierta == null) return avisar(context, 'Primero abre la caja.');
    await pedirMovimiento(context, _caja, cajaId: abierta.id, tipo: tipo);
  }

  Future<void> _cerrar() async {
    final abierta = _caja.actual;
    if (abierta == null) return avisar(context, 'La caja ya está cerrada.');
    final cerrada = await pedirCierre(context, _caja, abierta);
    final diferencia = cerrada?.diferencia;
    if (diferencia != null && mounted) {
      avisar(context, 'Caja cerrada. ${textoDiferencia(diferencia)}.');
    }
  }

  Future<void> _anular(MovimientoCaja movimiento) async {
    final seguro = await confirmar(
      context,
      titulo: '¿Anular este ${movimiento.tipo.nombre.toLowerCase()}?',
      mensaje: '${movimiento.motivo} · ${formatMoney(movimiento.monto)}',
      accion: 'Anular',
    );
    if (!seguro) return;

    try {
      await _caja.anularMovimiento(movimiento.id);
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
    }
  }

  Widget _botones() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.puedeMover) ...[
        Row(
          children: [
            for (final tipo in TipoCaja.values) ...[
              if (tipo == TipoCaja.egreso) const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () => _mover(tipo),
                  icon: Icon(
                    tipo == TipoCaja.ingreso
                        ? Icons.south_west
                        : Icons.north_east,
                  ),
                  label: Text(tipo.nombre),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
      ],
      if (widget.puedeAbrir)
        FilledButton.icon(
          onPressed: _cerrar,
          icon: const Icon(Icons.lock),
          label: const Text('Cerrar caja'),
        ),
    ],
  );

  Widget _contenido() {
    if (!_caja.conocida) {
      return EstadoCarga(
        cargando: _caja.cargando,
        error: _caja.error,
        onReintentar: _caja.cargar,
      );
    }
    final abierta = _caja.actual;

    return RefreshIndicator(
      onRefresh: _caja.cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        // Abajo queda libre para que "Acciones" no tape el final.
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
        children: [
          if (_caja.error != null) ...[
            Text(_caja.error!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
          ],
          if (abierta != null)
            ResumenCaja(
              caja: abierta,
              acciones: _botones(),
              onAnular: widget.puedeMover ? _anular : null,
            )
          else
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'La caja está cerrada',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Lo que se cobre ahora no entra en ningún turno.',
                    textAlign: TextAlign.center,
                  ),
                  if (widget.puedeAbrir) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _abrir,
                      icon: const Icon(Icons.lock_open),
                      label: const Text('Abrir caja'),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 12),
          _Historial(
            // Al abrir o cerrar, el historial cambia.
            key: ValueKey(abierta?.id),
            caja: _caja,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: widget.modulo.iconoActivo,
              title: widget.modulo.titulo,
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: _caja,
                builder: (context, _) => _contenido(),
              ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: widget.modulo,
          construidas: {
            'Abrir caja': _abrir,
            'Registrar ingreso': () => _mover(TipoCaja.ingreso),
            'Registrar egreso': () => _mover(TipoCaja.egreso),
            'Cerrar caja': _cerrar,
          },
        ),
      ],
    );
  }
}

class _Historial extends StatelessWidget {
  final CajaRepository caja;

  const _Historial({super.key, required this.caja});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fecha = DateFormat('dd/MM/yyyy HH:mm');

    return DatosRemotos<List<CajaCerrada>>(
      cargar: caja.historial,
      builder: (context, turnos, _) => turnos.isEmpty
          ? const SizedBox.shrink()
          : AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Cierres anteriores',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  for (final turno in turnos)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(fecha.format(turno.cerradaEl)),
                      subtitle: Text(
                        [
                          textoDiferencia(turno.diferencia),
                          ?turno.cerradaPor,
                        ].join(' · '),
                        style: turno.diferencia < -0.005
                            ? TextStyle(color: theme.colorScheme.error)
                            : null,
                      ),
                      trailing: Text(formatMoney(turno.contado)),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              CajaDetallePage(caja: caja, id: turno.id),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
