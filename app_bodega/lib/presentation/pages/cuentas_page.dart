import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../core/utils/referencia.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/contactos_repository.dart';
import '../../domain/repositories/cuentas_repository.dart';
import '../../domain/repositories/medios_pago_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/aviso.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/dialogos.dart';
import '../widgets/elegir_contacto.dart';
import '../widgets/estado_carga.dart';
import '../widgets/hoja_formulario.dart';
import '../widgets/numeros.dart';

final _dia = DateFormat('dd/MM/yyyy');

/// Cuentas por cobrar o por pagar: quién debe cuánto, y sus abonos.
class CuentasPage extends StatefulWidget {
  final AppModulo modulo;
  final TipoCuenta tipo;
  final CuentasRepository cuentas;
  final MediosPagoRepository medios;
  final ContactosRepository contactos;

  /// Registrar y anular abonos (y deudas).
  final bool puedeAbonar;

  const CuentasPage({
    super.key,
    required this.modulo,
    required this.tipo,
    required this.cuentas,
    required this.medios,
    required this.contactos,
    required this.puedeAbonar,
  });

  @override
  State<CuentasPage> createState() => _CuentasPageState();
}

class _CuentasPageState extends State<CuentasPage> {
  Cuentas? _datos;
  String? _error;

  bool get _cobrar => widget.tipo == TipoCuenta.cobrar;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final datos = await widget.cuentas.pendientes(widget.tipo);
      if (mounted) setState(() => _datos = datos);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  void _actualizar(Cuentas datos) => setState(() => _datos = datos);

  Future<void> _ver(CuentaPersona persona) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _CuentaPersonaPage(
        pagina: widget,
        contactoId: persona.contactoId,
        inicial: _datos!,
        onCambio: _actualizar,
      ),
    ),
  );

  /// Desde "Acciones": elegir a quién y abonarle.
  Future<void> _elegirYAbonar() async {
    final personas = [
      for (final p in _datos?.personas ?? const <CuentaPersona>[])
        if (p.contactoId != null) p,
    ];
    if (personas.isEmpty) {
      return avisar(context, 'No hay cuentas pendientes.');
    }
    final persona = await abrirFormulario<CuentaPersona>(
      context,
      titulo: _cobrar ? '¿Quién paga?' : '¿A quién pagas?',
      builder: (context) => Column(
        children: [
          for (final p in personas)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(p.nombre),
              trailing: Text(formatMoney(p.saldo)),
              onTap: () => Navigator.pop(context, p),
            ),
        ],
      ),
    );
    if (persona == null || !mounted) return;
    final nuevas = await pedirAbono(context, pagina: widget, persona: persona);
    if (nuevas != null && mounted) _actualizar(nuevas);
  }

  Future<void> _nuevaDeuda() async {
    final nuevas = await abrirFormulario<Cuentas>(
      context,
      titulo: 'Nueva deuda',
      builder: (_) => _FormularioDeuda(pagina: widget),
    );
    if (nuevas != null && mounted) _actualizar(nuevas);
  }

  Widget _contenido() {
    final datos = _datos;
    if (datos == null) {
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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_cobrar ? 'Te deben' : 'Debes'),
                Text(
                  formatMoney(datos.total),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (datos.personas.isEmpty)
            AppEmptyState(
              icon: widget.modulo.icono,
              title: 'Todo al día',
              message: _cobrar
                  ? 'Lo que vendas fiado aparecerá aquí.'
                  : 'Las compras al crédito aparecerán aquí.',
            ),
          for (final persona in datos.personas)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                onTap: () => _ver(persona),
                padding: EdgeInsets.zero,
                child: ListTile(
                  title: Text(persona.nombre),
                  subtitle: Text(
                    [
                      '${persona.documentos.length} '
                          '${persona.documentos.length == 1 ? 'pendiente' : 'pendientes'}',
                      ?persona.telefono,
                    ].join(' · '),
                  ),
                  trailing: Text(
                    formatMoney(persona.saldo),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Column(
        children: [
          AppPageHeader(
            icon: widget.modulo.iconoActivo,
            title: widget.modulo.titulo,
          ),
          Expanded(child: _contenido()),
        ],
      ),
      BotonAcciones(
        modulo: widget.modulo,
        construidas: {
          _cobrar ? 'Registrar cobro' : 'Registrar pago': _elegirYAbonar,
          'Nueva deuda': _nuevaDeuda,
        },
      ),
    ],
  );
}

/// Las ventas o deudas de una persona y lo que se les abonó.
class _CuentaPersonaPage extends StatefulWidget {
  final CuentasPage pagina;
  final int? contactoId;
  final Cuentas inicial;
  final ValueChanged<Cuentas> onCambio;

  const _CuentaPersonaPage({
    required this.pagina,
    required this.contactoId,
    required this.inicial,
    required this.onCambio,
  });

  @override
  State<_CuentaPersonaPage> createState() => _CuentaPersonaPageState();
}

class _CuentaPersonaPageState extends State<_CuentaPersonaPage> {
  late Cuentas _datos = widget.inicial;

  CuentasPage get _pagina => widget.pagina;

  /// Muestra cómo quedó; sin saldo se vuelve a la lista.
  void _aplicar(Cuentas nuevas) {
    widget.onCambio(nuevas);
    if (nuevas.de(widget.contactoId) == null) {
      avisar(context, 'Cuenta saldada.');
      Navigator.pop(context);
    } else {
      setState(() => _datos = nuevas);
    }
  }

  Future<void> _hacer(
    String titulo,
    String mensaje,
    Future<Cuentas> Function() tarea,
  ) async {
    final seguro = await confirmar(
      context,
      titulo: titulo,
      mensaje: mensaje,
      accion: 'Anular',
    );
    if (!seguro) return;

    try {
      final nuevas = await tarea();
      if (mounted) _aplicar(nuevas);
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
    }
  }

  Future<void> _abonar(CuentaPersona persona) async {
    final nuevas = await pedirAbono(context, pagina: _pagina, persona: persona);
    if (nuevas != null && mounted) _aplicar(nuevas);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final persona = _datos.de(widget.contactoId);
    if (persona == null) return const Scaffold();
    final cobrar = _pagina.tipo == TipoCuenta.cobrar;
    final abono = _pagina.tipo.abono;

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: _pagina.modulo.iconoActivo,
            title: persona.nombre,
            subtitle: 'Debe ${formatMoney(persona.saldo)}',
            trailing: IconButton(
              tooltip: 'Cerrar',
              color: Colors.white,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final d in persona.documentos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d.concepto,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    Text(
                                      [
                                        _dia.format(d.fecha),
                                        if (d.vence != null)
                                          'vence ${_dia.format(d.vence!)}',
                                        'de ${formatMoney(d.total)}',
                                      ].join(' · '),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                formatMoney(d.saldo),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          for (final a in d.abonos)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              leading: const Icon(Icons.check_circle_outline),
                              title: Text(
                                '${formatMoney(a.monto)} · ${a.medio}',
                              ),
                              subtitle: Text(_dia.format(a.fecha)),
                              trailing: !_pagina.puedeAbonar
                                  ? null
                                  : IconButton(
                                      tooltip: 'Anular $abono',
                                      icon: const Icon(Icons.undo),
                                      onPressed: () => _hacer(
                                        '¿Anular este $abono?',
                                        'Vuelve a quedar pendiente '
                                            '${formatMoney(a.monto)}.',
                                        () => _pagina.cuentas.anularAbono(a.id),
                                      ),
                                    ),
                            ),
                          if (d.manual && _pagina.puedeAbonar)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () => _hacer(
                                  '¿Anular esta deuda?',
                                  d.concepto,
                                  () => _pagina.cuentas.anularDeuda(d.id),
                                ),
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Anular deuda'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: !_pagina.puedeAbonar || persona.contactoId == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: () => _abonar(persona),
                  icon: const Icon(Icons.payments),
                  label: Text(cobrar ? 'Registrar cobro' : 'Registrar pago'),
                ),
              ),
            ),
    );
  }
}

/// Hoja para cobrar o pagar a una persona. Devuelve cómo quedaron las cuentas.
Future<Cuentas?> pedirAbono(
  BuildContext context, {
  required CuentasPage pagina,
  required CuentaPersona persona,
}) => abrirFormulario<Cuentas>(
  context,
  titulo: pagina.tipo == TipoCuenta.cobrar
      ? 'Cobrar a ${persona.nombre}'
      : 'Pagar a ${persona.nombre}',
  builder: (_) => _FormularioAbono(pagina: pagina, persona: persona),
);

class _FormularioAbono extends StatefulWidget {
  final CuentasPage pagina;
  final CuentaPersona persona;

  const _FormularioAbono({required this.pagina, required this.persona});

  @override
  State<_FormularioAbono> createState() => _FormularioAbonoState();
}

class _FormularioAbonoState extends State<_FormularioAbono> {
  late final _monto = TextEditingController(
    text: widget.persona.saldo.toStringAsFixed(2),
  );

  /// Para no abonar dos veces si se reintenta.
  final _referencia = nuevaReferencia();
  List<MedioPago>? _medios;
  MedioPago? _medio;
  String? _error;
  bool _deCaja = true;

  bool get _pagar => widget.pagina.tipo == TipoCuenta.pagar;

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

    final cuentas = await widget.pagina.cuentas.abonar(
      widget.pagina.tipo,
      contactoId: widget.persona.contactoId!,
      monto: monto,
      medioId: _medio!.id,
      referencia: _referencia,
      deCaja: _pagar && _medio!.tipo == TipoPago.efectivo && _deCaja,
    );
    if (mounted) Navigator.pop(context, cuentas);
  }

  @override
  Widget build(BuildContext context) {
    final medios = _medios;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Debe ${formatMoney(widget.persona.saldo)}'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('abono-monto'),
          controller: _monto,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
        if (_pagar && _medio?.tipo == TipoPago.efectivo)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('El dinero sale de la caja'),
            value: _deCaja,
            onChanged: (v) => setState(() => _deCaja = v),
          ),
        const SizedBox(height: 16),
        BotonEnviar(
          texto: _pagar ? 'Guardar pago' : 'Guardar cobro',
          enviar: _medio == null ? null : _guardar,
        ),
      ],
    );
  }
}

class _FormularioDeuda extends StatefulWidget {
  final CuentasPage pagina;

  const _FormularioDeuda({required this.pagina});

  @override
  State<_FormularioDeuda> createState() => _FormularioDeudaState();
}

class _FormularioDeudaState extends State<_FormularioDeuda> {
  final _concepto = TextEditingController();
  final _monto = TextEditingController();
  Contacto? _proveedor;
  int? _dias;

  @override
  void dispose() {
    _concepto.dispose();
    _monto.dispose();
    super.dispose();
  }

  Future<void> _elegir() async {
    final elegido = await elegirContacto(
      context,
      contactos: widget.pagina.contactos,
      tipo: TipoContacto.proveedor,
      puedeCrear: true,
    );
    if (elegido != null && mounted) setState(() => _proveedor = elegido);
  }

  Future<void> _guardar() async {
    final proveedor = _proveedor;
    final monto = leerNumero(_monto.text) ?? 0;
    if (proveedor == null) throw const ApiException('Elige el proveedor.');
    if (_concepto.text.trim().isEmpty) {
      throw const ApiException('Escribe por qué se debe.');
    }
    if (monto <= 0) throw const ApiException('Escribe cuánto.');

    final hoy = DateTime.now();
    final dias = _dias;
    final cuentas = await widget.pagina.cuentas.nuevaDeuda(
      proveedorId: proveedor.id,
      concepto: _concepto.text.trim(),
      monto: monto,
      vence: dias == null
          ? null
          : DateTime(hoy.year, hoy.month, hoy.day + dias),
    );
    if (mounted) Navigator.pop(context, cuentas);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: _elegir,
        icon: const Icon(Icons.local_shipping_outlined),
        label: Text(_proveedor?.nombre ?? 'Elegir proveedor'),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('deuda-concepto'),
        controller: _concepto,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: '¿Por qué se debe?'),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('deuda-monto'),
        controller: _monto,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Monto',
          prefixText: 'S/ ',
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final dias in const [7, 15, 30])
            ChoiceChip(
              label: Text('Vence en $dias días'),
              selected: _dias == dias,
              onSelected: (si) => setState(() => _dias = si ? dias : null),
            ),
        ],
      ),
      const SizedBox(height: 16),
      BotonEnviar(texto: 'Guardar deuda', enviar: _guardar),
    ],
  );
}
