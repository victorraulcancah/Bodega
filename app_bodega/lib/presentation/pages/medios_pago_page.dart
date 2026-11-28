import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/medios_pago_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/dialogos.dart';
import '../widgets/hoja_formulario.dart';

/// El icono de cada tipo de pago.
IconData iconoDePago(TipoPago tipo) => switch (tipo) {
  TipoPago.efectivo => Icons.payments_outlined,
  TipoPago.digital => Icons.qr_code_2,
  TipoPago.credito => Icons.request_quote_outlined,
};

/// Las formas de pago que acepta la bodega.
class MediosPagoPage extends StatefulWidget {
  final AppModulo modulo;
  final MediosPagoRepository medios;
  final bool puedeCrear;

  const MediosPagoPage({
    super.key,
    required this.modulo,
    required this.medios,
    required this.puedeCrear,
  });

  @override
  State<MediosPagoPage> createState() => _MediosPagoPageState();
}

class _MediosPagoPageState extends State<MediosPagoPage> {
  final _lista = GlobalKey<DatosRemotosState<List<MedioPago>>>();

  Future<void> _abrir([MedioPago? medio]) async {
    final listo = await abrirFormulario<bool>(
      context,
      titulo: medio == null ? 'Nuevo método de pago' : medio.nombre,
      builder: (_) => _Formulario(medios: widget.medios, medio: medio),
    );
    if (listo == true) await _lista.currentState?.recargar();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: widget.modulo.iconoActivo,
              title: widget.modulo.titulo,
              subtitle: 'Con qué te pueden pagar',
            ),
            Expanded(
              child: DatosRemotos<List<MedioPago>>(
                key: _lista,
                cargar: () => widget.medios.listar(todos: true),
                builder: (context, medios, recargar) => RefreshIndicator(
                  onRefresh: recargar,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                    children: [
                      for (final m in medios)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            onTap: widget.puedeCrear ? () => _abrir(m) : null,
                            padding: EdgeInsets.zero,
                            child: ListTile(
                              leading: Icon(iconoDePago(m.tipo)),
                              title: Text(m.nombre),
                              subtitle: Text(
                                [m.tipo.nombre, ?m.detalle].join(' · '),
                              ),
                              trailing: !m.activo
                                  ? Text(
                                      'Apagado',
                                      style: TextStyle(color: scheme.error),
                                    )
                                  : widget.puedeCrear
                                  ? const Icon(Icons.chevron_right)
                                  : null,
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
          construidas: {'Nuevo método': _abrir},
        ),
      ],
    );
  }
}

class _Formulario extends StatefulWidget {
  final MediosPagoRepository medios;

  /// null para crear uno nuevo.
  final MedioPago? medio;

  const _Formulario({required this.medios, this.medio});

  @override
  State<_Formulario> createState() => _FormularioState();
}

class _FormularioState extends State<_Formulario> {
  late final _nombre = TextEditingController(text: widget.medio?.nombre);
  late final _detalle = TextEditingController(text: widget.medio?.detalle);
  late TipoPago _tipo = widget.medio?.tipo ?? TipoPago.digital;
  late bool _activo = widget.medio?.activo ?? true;

  @override
  void dispose() {
    _nombre.dispose();
    _detalle.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) {
      throw const ApiException('Escribe el nombre.');
    }
    final detalle = _detalle.text.trim().isEmpty ? null : _detalle.text.trim();
    final medio = widget.medio;

    if (medio == null) {
      await widget.medios.crear(nombre: nombre, tipo: _tipo, detalle: detalle);
    } else {
      await widget.medios.actualizar(
        medio.id,
        nombre: nombre,
        detalle: detalle,
        activo: _activo,
      );
    }
    if (mounted) Navigator.pop(context, true);
  }

  String? _error;

  Future<void> _eliminar() async {
    final medio = widget.medio!;
    final seguro = await confirmar(
      context,
      titulo: '¿Eliminar ${medio.nombre}?',
      mensaje: 'Solo se puede si nunca se usó; si no, apágalo.',
    );
    if (!seguro) return;

    try {
      await widget.medios.eliminar(medio.id);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nuevo = widget.medio == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('medio-nombre'),
          controller: _nombre,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nombre',
            hintText: 'Tarjeta, Transferencia BCP…',
          ),
        ),
        const SizedBox(height: 12),
        if (nuevo) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final tipo in TipoPago.values)
                ChoiceChip(
                  label: Text(tipo.nombre),
                  selected: _tipo == tipo,
                  onSelected: (_) => setState(() => _tipo = tipo),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(_tipo.explicacion, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
        ],
        TextField(
          key: const Key('medio-detalle'),
          controller: _detalle,
          decoration: const InputDecoration(
            labelText: 'Dato para el cliente (opcional)',
            hintText: 'Yape 999 999 999',
          ),
        ),
        if (!nuevo)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Disponible al cobrar'),
            value: _activo,
            onChanged: (v) => setState(() => _activo = v),
          ),
        const SizedBox(height: 16),
        BotonEnviar(texto: 'Guardar método', enviar: _guardar),
        if (!nuevo)
          TextButton.icon(
            onPressed: _eliminar,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Eliminar método'),
          ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}
