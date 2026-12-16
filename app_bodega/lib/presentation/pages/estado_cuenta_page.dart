import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/cambios_en_vivo.dart';
import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../core/utils/referencia.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/cuentas_repository.dart';
import '../../domain/repositories/medios_pago_repository.dart';
import '../components/components.dart';
import '../utils/visor_pdf.dart';
import '../widgets/aviso.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/estado_carga.dart';
import '../widgets/hoja_formulario.dart';
import '../widgets/numeros.dart';

final _momento = DateFormat('dd/MM/yyyy HH:mm');

/// La cuenta de un cliente: cuánto debe o tiene a favor, su línea de crédito y
/// todo lo que se movió. Desde aquí deja anticipos.
class EstadoCuentaPage extends StatefulWidget {
  final CuentasRepository cuentas;
  final MediosPagoRepository medios;
  final int clienteId;
  final String nombre;

  /// Recibir anticipos y devolverlos.
  final bool puedeCobrar;

  /// Ponerle o quitarle el tope de crédito.
  final bool puedeDarCredito;

  /// Entra directo a anotar el anticipo.
  final bool pedirAnticipo;

  /// Entra directo a poner la línea de crédito.
  final bool pedirLinea;

  const EstadoCuentaPage({
    super.key,
    required this.cuentas,
    required this.medios,
    required this.clienteId,
    required this.nombre,
    required this.puedeCobrar,
    required this.puedeDarCredito,
    this.pedirAnticipo = false,
    this.pedirLinea = false,
  });

  @override
  State<EstadoCuentaPage> createState() => _EstadoCuentaPageState();
}

class _EstadoCuentaPageState extends State<EstadoCuentaPage> {
  EstadoCuenta? _estado;
  String? _error;
  bool _bajando = false;

  @override
  void dispose() {
    cambiosEnVivo.removeListener(_cargar);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    cambiosEnVivo.addListener(_cargar);
    _cargar().then((_) {
      if (!mounted || _estado == null) return;
      if (widget.pedirAnticipo) {
        _dinero();
      } else if (widget.pedirLinea) {
        _linea();
      }
    });
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final estado = await widget.cuentas.estado(widget.clienteId);
      if (mounted) setState(() => _estado = estado);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  /// Recibir un anticipo o, con [devolver], entregar de lo que tiene a favor.
  Future<void> _dinero({bool devolver = false}) async {
    final nuevo = await abrirFormulario<EstadoCuenta>(
      context,
      titulo: devolver ? 'Devolver dinero' : 'Recibir anticipo',
      builder: (_) => _FormularioDinero(
        pagina: widget,
        estado: _estado!,
        devolver: devolver,
      ),
    );
    if (nuevo != null && mounted) setState(() => _estado = nuevo);
  }

  Future<void> _linea() async {
    final nuevo = await abrirFormulario<EstadoCuenta>(
      context,
      titulo: 'Línea de crédito',
      builder: (_) => _FormularioLinea(pagina: widget, estado: _estado!),
    );
    if (nuevo != null && mounted) setState(() => _estado = nuevo);
  }

  Future<void> _pdf() async {
    setState(() => _bajando = true);
    try {
      final bytes = await widget.cuentas.estadoPdf(widget.clienteId);
      if (!mounted) return;
      setState(() => _bajando = false);
      await VisorPdf.abrir(context, bytes, 'estado-de-cuenta.pdf');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _bajando = false);
      avisar(context, e.mensaje);
    }
  }

  Widget _resumen(EstadoCuenta estado) {
    final theme = Theme.of(context);
    final aFavor = estado.aFavor > 0;
    final limite = estado.limiteCredito;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            aFavor ? 'Tiene a favor' : 'Debe',
            style: theme.textTheme.labelLarge,
          ),
          Text(
            formatMoney(aFavor ? estado.aFavor : estado.deuda),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: aFavor
                  ? theme.colorScheme.primary
                  : estado.deuda > 0
                  ? theme.colorScheme.error
                  : null,
            ),
          ),
          Text(
            limite == null
                ? 'Sin tope de crédito'
                : 'Línea de ${formatMoney(limite)} · '
                      'disponible ${formatMoney(estado.disponible ?? 0)}',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.puedeCobrar)
                FilledButton.icon(
                  onPressed: _dinero,
                  icon: const Icon(Icons.savings_outlined),
                  label: const Text('Recibir anticipo'),
                ),
              if (widget.puedeCobrar && aFavor)
                OutlinedButton.icon(
                  onPressed: () => _dinero(devolver: true),
                  icon: const Icon(Icons.undo),
                  label: const Text('Devolver'),
                ),
              if (widget.puedeDarCredito)
                OutlinedButton.icon(
                  onPressed: _linea,
                  icon: const Icon(Icons.speed),
                  label: const Text('Línea de crédito'),
                ),
              OutlinedButton.icon(
                onPressed: _bajando ? null : _pdf,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _contenido() {
    final estado = _estado;
    if (estado == null) {
      return EstadoCarga(
        cargando: _error == null,
        error: _error,
        onReintentar: _cargar,
      );
    }
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _resumen(estado),
          const SizedBox(height: 16),
          if (estado.movimientos.isEmpty)
            const AppEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Sin movimientos',
              message: 'Lo que lleve fiado y lo que deje aparecerá aquí.',
            ),
          // Lo último primero.
          for (final m in estado.movimientos.reversed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(
                m.cargo > 0 ? Icons.add_circle_outline : Icons.check_circle,
                color: m.cargo > 0
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
              title: Text(m.concepto),
              subtitle: Text(_momento.format(m.fecha)),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    m.cargo > 0
                        ? '+ ${formatMoney(m.cargo)}'
                        : '- ${formatMoney(m.abono)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    m.saldo < 0
                        ? 'a favor ${formatMoney(-m.saldo)}'
                        : 'debe ${formatMoney(m.saldo)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        AppPageHeader(
          icon: Icons.account_balance_wallet,
          title: widget.nombre,
          subtitle: 'Estado de cuenta',
          trailing: IconButton(
            tooltip: 'Cerrar',
            color: Colors.white,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ),
        Expanded(child: _contenido()),
      ],
    ),
  );
}

class _FormularioDinero extends StatefulWidget {
  final EstadoCuentaPage pagina;
  final EstadoCuenta estado;
  final bool devolver;

  const _FormularioDinero({
    required this.pagina,
    required this.estado,
    required this.devolver,
  });

  @override
  State<_FormularioDinero> createState() => _FormularioDineroState();
}

class _FormularioDineroState extends State<_FormularioDinero> {
  late final _monto = TextEditingController(
    text: widget.devolver ? widget.estado.aFavor.toStringAsFixed(2) : '',
  );

  /// Para no anotarlo dos veces si se reintenta.
  final _referencia = nuevaReferencia();
  List<MedioPago>? _medios;
  MedioPago? _medio;
  String? _error;
  bool _deCaja = true;

  @override
  void initState() {
    super.initState();
    _cargarMedios();
  }

  Future<void> _cargarMedios() async {
    try {
      final medios = [
        for (final m in await widget.pagina.medios.listar())
          if (m.tipo != TipoPago.credito) m,
      ];
      if (!mounted) return;
      setState(() {
        _medios = medios;
        _medio = medios.firstOrNull;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  void dispose() {
    _monto.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final monto = leerNumero(_monto.text) ?? 0;
    if (monto <= 0) throw const ApiException('Escribe cuánto.');

    final cuentas = widget.pagina.cuentas;
    final id = widget.pagina.clienteId;
    final estado = widget.devolver
        ? await cuentas.devolver(
            id,
            monto: monto,
            medioId: _medio!.id,
            referencia: _referencia,
            deCaja: _deCaja,
          )
        : await cuentas.anticipar(
            id,
            monto: monto,
            medioId: _medio!.id,
            referencia: _referencia,
          );
    if (mounted) Navigator.pop(context, estado);
  }

  @override
  Widget build(BuildContext context) {
    final medios = _medios;
    final deuda = widget.estado.deuda;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.devolver
              ? 'Tiene ${formatMoney(widget.estado.aFavor)} a favor.'
              : deuda > 0
              ? 'Debe ${formatMoney(deuda)}: primero se paga eso y lo que '
                    'sobre queda a su favor.'
              : 'Queda a su favor y se descuenta cuando lleve fiado.',
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('anticipo-monto'),
          controller: _monto,
          autofocus: !widget.devolver,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: soloDecimal,
          decoration: const InputDecoration(
            labelText: 'Monto',
            prefixText: 'S/ ',
          ),
        ),
        const SizedBox(height: 8),
        if (medios == null)
          _error == null ? const LinearProgressIndicator() : Text(_error!)
        else
          Wrap(
            spacing: 8,
            children: [
              for (final m in medios)
                ChoiceChip(
                  label: Text(m.nombre),
                  selected: _medio?.id == m.id,
                  onSelected: (_) => setState(() => _medio = m),
                ),
            ],
          ),
        if (widget.devolver && _medio?.tipo == TipoPago.efectivo)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('El dinero sale de la caja'),
            value: _deCaja,
            onChanged: (v) => setState(() => _deCaja = v),
          ),
        const SizedBox(height: 16),
        BotonEnviar(
          texto: widget.devolver ? 'Guardar devolución' : 'Guardar anticipo',
          enviar: _medio == null ? null : _guardar,
        ),
      ],
    );
  }
}

class _FormularioLinea extends StatefulWidget {
  final EstadoCuentaPage pagina;
  final EstadoCuenta estado;

  const _FormularioLinea({required this.pagina, required this.estado});

  @override
  State<_FormularioLinea> createState() => _FormularioLineaState();
}

class _FormularioLineaState extends State<_FormularioLinea> {
  late final _limite = TextEditingController(
    text: widget.estado.limiteCredito?.toStringAsFixed(2) ?? '',
  );

  @override
  void dispose() {
    _limite.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final estado = await widget.pagina.cuentas.fijarLinea(
      widget.pagina.clienteId,
      _limite.text.trim().isEmpty ? null : leerNumero(_limite.text),
    );
    if (mounted) Navigator.pop(context, estado);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Lo máximo que puede deber. Vacío: sin tope. En 0: no se le fía.',
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('linea-limite'),
        controller: _limite,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: soloDecimal,
        decoration: const InputDecoration(
          labelText: 'Línea de crédito',
          prefixText: 'S/ ',
        ),
      ),
      const SizedBox(height: 16),
      BotonEnviar(texto: 'Guardar línea', enviar: _guardar),
    ],
  );
}
