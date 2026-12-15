import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/contactos_repository.dart';
import 'comprobante_campos.dart';
import 'elegir_contacto.dart';
import 'numeros.dart';

/// Los billetes con los que se suele pagar.
const _billetes = [10.0, 20.0, 50.0, 100.0, 200.0];

/// Lo que la hoja necesita saber al corregir una venta ya cobrada.
class CorreccionCobro {
  /// Lo que esa venta dejó en efectivo.
  final double efectivoAntes;

  /// Si entró en el turno de caja que está abierto.
  final bool delTurno;

  const CorreccionCobro({required this.efectivoAntes, required this.delTurno});
}

/// Hoja para cobrar con uno de los [medios] de la bodega (al menos uno).
/// Devuelve el [Pago], o null si se cierra.
///
/// Con [facturacion] se puede pedir boleta o factura (empieza en [comprobante]);
/// con [anterior] se recupera lo escrito en un intento que no se pudo guardar.
/// Con [correccion] se cambia cómo se pagó una venta ya cobrada.
Future<Pago?> pedirPago(
  BuildContext context, {
  required double total,
  required List<MedioPago> medios,
  SituacionFacturacion? facturacion,
  TipoComprobante? comprobante,
  Pago? anterior,
  ContactosRepository? contactos,
  bool puedeCrearCliente = false,
  CorreccionCobro? correccion,
}) => showModalBottomSheet<Pago>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _CobroSheet(
    total: total,
    medios: medios,
    facturacion: facturacion,
    comprobante: comprobante,
    anterior: anterior,
    contactos: contactos,
    puedeCrearCliente: puedeCrearCliente,
    correccion: correccion,
  ),
);

class _CobroSheet extends StatefulWidget {
  final double total;
  final List<MedioPago> medios;
  final SituacionFacturacion? facturacion;
  final TipoComprobante? comprobante;
  final Pago? anterior;
  final ContactosRepository? contactos;
  final bool puedeCrearCliente;
  final CorreccionCobro? correccion;

  const _CobroSheet({
    required this.total,
    required this.medios,
    required this.facturacion,
    required this.comprobante,
    required this.anterior,
    required this.contactos,
    required this.puedeCrearCliente,
    required this.correccion,
  });

  @override
  State<_CobroSheet> createState() => _CobroSheetState();
}

class _CobroSheetState extends State<_CobroSheet> {
  Pago? get _anterior => widget.anterior;

  /// El de antes o, si no, efectivo, que es lo más común.
  late MedioPago _medio = widget.medios.firstWhere(
    (m) => m.id == _anterior?.medio.id,
    orElse: () => widget.medios.firstWhere(
      (m) => m.tipo == TipoPago.efectivo,
      orElse: () => widget.medios.first,
    ),
  );

  /// null: nota de venta.
  late TipoComprobante? _comprobante = widget.facturacion?.disponible ?? false
      ? _anterior?.comprobante?.tipo ?? widget.comprobante
      : null;

  /// Empieza con el pago exacto; al corregir, con lo que se había recibido.
  late final _recibido = TextEditingController(
    text: switch (_anterior?.recibido) {
      final double antes
          when widget.correccion != null && antes >= widget.total =>
        antes.toStringAsFixed(2),
      _ => widget.total.toStringAsFixed(2),
    },
  );

  /// Al corregir una venta de otro turno: si la diferencia se mueve en la caja.
  bool _moverCaja = true;

  /// Cuánto efectivo cambia con la corrección de una venta de otro turno.
  double get _diferencia {
    final correccion = widget.correccion;
    if (correccion == null || correccion.delTurno) return 0;

    final ahora = _medio.tipo == TipoPago.efectivo ? widget.total : 0.0;
    return ahora - correccion.efectivoAntes;
  }

  late final _cliente = TextEditingController(text: _anterior?.cliente);
  late final _datos = ClienteControl(_anterior?.comprobante);

  @override
  void dispose() {
    _recibido.dispose();
    _cliente.dispose();
    _datos.dispose();
    super.dispose();
  }

  bool get _fiado => _medio.tipo == TipoPago.credito;

  /// El cliente guardado que se eligió.
  Contacto? _elegido;

  Future<void> _elegirCliente() async {
    final cliente = await elegirContacto(
      context,
      contactos: widget.contactos!,
      tipo: TipoContacto.cliente,
      puedeCrear: widget.puedeCrearCliente,
    );
    if (cliente == null || !mounted) return;

    setState(() {
      _elegido = cliente;
      _cliente.text = cliente.nombre;
      _datos.nombre.text = cliente.nombre;
      _datos.documento.text = cliente.documento ?? '';
      _datos.direccion.text = cliente.direccion ?? '';
    });
  }

  /// Vale mientras no se haya escrito otro nombre encima.
  int? get _clienteId {
    final elegido = _elegido;
    if (elegido == null) {
      // Al corregir sigue el mismo cliente mientras no se cambie el nombre.
      final antes = _anterior;
      return widget.correccion != null &&
              _fiado &&
              antes?.cliente != null &&
              _cliente.text.trim() == antes!.cliente
          ? antes.clienteId
          : null;
    }
    if (!_fiado && _comprobante == null) return null;
    final escrito = _pideDeudor ? _cliente.text : _datos.nombre.text;
    return escrito.trim() == elegido.nombre ? elegido.id : null;
  }

  /// En la factura fiada, quién debe es la razón social.
  bool get _pideDeudor => _fiado && _comprobante != TipoComprobante.factura;

  /// En la boleta fiada el nombre es el de quien debe: no se pide dos veces.
  bool get _conNombre => !(_fiado && _comprobante == TipoComprobante.boleta);

  Pago get _pago {
    final tipo = _comprobante;

    return Pago(
      _medio,
      recibido: _medio.tipo == TipoPago.efectivo
          ? leerNumero(_recibido.text) ?? 0
          : null,
      cliente: _pideDeudor ? _cliente.text.trim() : null,
      clienteId: _clienteId,
      comprobante: tipo == null
          ? null
          : _datos.datos(tipo, fiado: _fiado, conNombre: _conNombre),
      moverCaja: _moverCaja,
    );
  }

  /// Lo que falta para poder confirmar. El servidor lo vuelve a revisar.
  String? _problema(Pago pago) {
    if (_medio.tipo == TipoPago.efectivo &&
        pago.recibido! < widget.total - 0.001) {
      return 'Faltan ${formatMoney(widget.total - pago.recibido!)}.';
    }
    if (_pideDeudor && pago.cliente!.isEmpty) {
      return 'Escribe quién se lleva fiado.';
    }
    final tipo = _comprobante;
    return tipo == null ? null : _datos.falta(tipo, fiado: _fiado);
  }

  Widget _billete(String texto, double monto) => ActionChip(
    label: Text(texto),
    onPressed: () => setState(() => _recibido.text = monto.toStringAsFixed(2)),
  );

  /// Nota de venta, boleta o factura.
  List<Widget> _elegirComprobante(ThemeData theme) {
    final situacion = widget.facturacion;
    if (situacion == null) return const [];
    final tipo = _comprobante;

    return [
      Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Nota de venta'),
            selected: tipo == null,
            onSelected: (_) => setState(() => _comprobante = null),
          ),
          for (final t in TipoComprobante.deVenta)
            ChoiceChip(
              label: Text(t.nombre),
              selected: tipo == t,
              onSelected: situacion.disponible
                  ? (_) => setState(() => _comprobante = t)
                  : null,
            ),
        ],
      ),
      if (!situacion.disponible)
        Text(
          'Sin boleta ni factura: ${situacion.motivo}',
          style: theme.textTheme.bodySmall,
        ),
      const SizedBox(height: 10),
      if (tipo != null)
        CamposComprobante(
          tipo: tipo,
          cliente: _datos,
          total: widget.total,
          fiado: _fiado,
          situacion: situacion,
          conNombre: _conNombre,
          onCambio: () => setState(() {}),
        ),
      const Divider(height: 16),
    ];
  }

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
            Text(
              widget.correccion == null ? 'Cobrar' : 'Cómo se pagó',
              style: theme.textTheme.titleLarge,
            ),
            Text(
              formatMoney(widget.total),
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            ..._elegirComprobante(theme),
            if (widget.contactos != null && (_fiado || _comprobante != null))
              TextButton.icon(
                onPressed: _elegirCliente,
                icon: const Icon(Icons.person_search),
                label: const Text('Elegir cliente guardado'),
              ),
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
                  inputFormatters: soloDecimal,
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
                if (pago.recibido! >= widget.total - 0.001) ...[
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
                if (_pideDeudor)
                  TextField(
                    key: const Key('cobro-cliente'),
                    controller: _cliente,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: '¿Quién se lleva fiado?',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  )
                else
                  Text(
                    'Queda como deuda del cliente de la factura.',
                    style: theme.textTheme.bodyMedium,
                  ),
              ],
              TipoPago.digital => [
                Text(
                  'Confirma que el pago llegó antes de entregar.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            },
            if (_diferencia.abs() >= 0.005)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${_diferencia > 0 ? 'Entran a' : 'Salen de'} la caja de '
                  'ahora ${formatMoney(_diferencia.abs())}',
                ),
                subtitle: const Text('Apágalo si solo estaba mal anotado.'),
                value: _moverCaja,
                onChanged: (v) => setState(() => _moverCaja = v),
              ),
            if (problema != null) ...[
              const SizedBox(height: 8),
              Text(problema, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: problema == null
                  ? () => Navigator.pop(context, pago)
                  : null,
              child: Text(
                widget.correccion == null
                    ? 'Confirmar venta'
                    : 'Guardar cambios',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
