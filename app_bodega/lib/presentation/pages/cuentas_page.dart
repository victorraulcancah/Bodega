import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/cambios_en_vivo.dart';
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
import '../widgets/filtros.dart';
import '../widgets/hoja_formulario.dart';
import '../widgets/numeros.dart';
import 'estado_cuenta_page.dart';

final _dia = DateFormat('dd/MM/yyyy');

/// Lo abonado en los documentos de una persona.
double _abonado(CuentaPersona persona) => persona.documentos.fold(
  0,
  (suma, d) => suma + d.abonos.fold(0, (s, a) => s + a.monto),
);

/// Cuentas por cobrar o por pagar: quién debe cuánto, y sus abonos.
class CuentasPage extends StatefulWidget {
  final AppModulo modulo;
  final TipoCuenta tipo;
  final CuentasRepository cuentas;
  final MediosPagoRepository medios;
  final ContactosRepository contactos;

  /// Registrar y anular abonos (y deudas).
  final bool puedeAbonar;

  /// Ponerle tope de crédito a un cliente.
  final bool puedeDarCredito;

  /// El plan trae estados de cuenta y anticipos.
  final bool conCredito;

  const CuentasPage({
    super.key,
    this.puedeDarCredito = false,
    this.conCredito = true,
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

  /// Muestra lo que ya se terminó de pagar, para poder corregirlo.
  bool _pagadas = false;
  String _busqueda = '';

  bool get _cobrar => widget.tipo == TipoCuenta.cobrar;

  @override
  void initState() {
    super.initState();
    cambiosEnVivo.addListener(_cargar);
    _cargar();
  }

  @override
  void dispose() {
    cambiosEnVivo.removeListener(_cargar);
    super.dispose();
  }

  Future<void> _cargar() async {
    final pagadas = _pagadas;
    setState(() => _error = null);
    try {
      final datos = pagadas
          ? await widget.cuentas.pagadas(widget.tipo)
          : await widget.cuentas.pendientes(widget.tipo);
      // Pudo cambiar de vista mientras respondía.
      if (mounted && pagadas == _pagadas) setState(() => _datos = datos);
    } on ApiException catch (e) {
      if (mounted && pagadas == _pagadas) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _mostrar(bool pagadas) {
    setState(() {
      _pagadas = pagadas;
      _datos = null;
    });
    return _cargar();
  }

  void _actualizar(Cuentas datos) => setState(() => _datos = datos);

  Future<void> _filtrar() async {
    final nuevo = await pedirFiltros<bool>(
      context,
      actual: _pagadas,
      vacio: false,
      campos: (valor, cambiar) => [
        FiltroOpciones<bool>(
          etiqueta: 'Estado',
          valor: valor,
          opciones: const [(false, 'Pendientes'), (true, 'Pagadas')],
          onCambio: cambiar,
        ),
      ],
    );
    if (nuevo != null && mounted && nuevo != _pagadas) await _mostrar(nuevo);
  }

  /// Cuánto se debe (o ya se pagó) y a cuántas personas.
  Future<void> _verResumen() {
    final datos = _datos;
    if (datos == null) return Future.value();

    final cantidad = datos.personas.length;
    final etiqueta = _pagadas
        ? (_cobrar ? 'Ya cobrado' : 'Ya pagado')
        : (_cobrar ? 'Te deben' : 'Debes');

    return abrirResumen(
      context,
      titulo: _cobrar ? 'Cuentas por cobrar' : 'Cuentas por pagar',
      tarjetas: (_) => TarjetasInfo(
        tarjetas: [
          TarjetaInfo(
            icono: _cobrar ? Icons.request_quote : Icons.money_off,
            etiqueta: etiqueta,
            valor: formatMoney(datos.total),
            color: _cobrar ? const Color(0xFFD97706) : const Color(0xFFDC2626),
          ),
          TarjetaInfo(
            icono: _cobrar ? Icons.people_alt : Icons.local_shipping,
            etiqueta: _cobrar ? 'Clientes' : 'Proveedores',
            valor: '$cantidad',
            color: const Color(0xFF0E90C7),
          ),
        ],
      ),
    );
  }

  Future<void> _ver(CuentaPersona persona) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _CuentaPersonaPage(
        pagina: widget,
        contactoId: persona.contactoId,
        inicial: _datos!,
        pagadas: _pagadas,
        onCambio: _actualizar,
      ),
    ),
  );

  /// El estado de cuenta de un cliente; al volver se mira cómo quedó.
  Future<void> _estado(int id, String nombre, {bool anticipo = false}) async {
    await abrirEstado(context, widget, id, nombre, anticipo: anticipo);
    if (mounted) await _cargar();
  }

  /// Desde "Acciones": quién deja plata por adelantado.
  Future<void> _anticipo() async {
    final cliente = await elegirContacto(
      context,
      contactos: widget.contactos,
      tipo: TipoContacto.cliente,
      puedeCrear: true,
    );
    if (cliente != null && mounted) {
      await _estado(cliente.id, cliente.nombre, anticipo: true);
    }
  }

  /// Desde "Acciones": elegir a quién y abonarle.
  Future<void> _elegirYAbonar() async {
    if (_pagadas) await _mostrar(false);
    if (!mounted) return;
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
    if (nuevas == null || !mounted) return;
    // Lo que responde es lo pendiente.
    setState(() {
      _pagadas = false;
      _datos = nuevas;
    });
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
    final buscado = _busqueda.trim().toLowerCase();
    final personas = [
      for (final p in datos.personas)
        if (p.nombre.toLowerCase().contains(buscado)) p,
    ];

    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
        children: [
          if (personas.isEmpty && (datos.aFavor.isEmpty || _pagadas))
            AppEmptyState(
              icon: widget.modulo.icono,
              title: datos.personas.isNotEmpty
                  ? 'Nadie coincide'
                  : _pagadas
                  ? 'Nada pagado todavía'
                  : 'Todo al día',
              message: datos.personas.isNotEmpty
                  ? 'Prueba con otro nombre.'
                  : _pagadas
                  ? 'Lo que se termine de pagar aparecerá aquí.'
                  : _cobrar
                  ? 'Lo que vendas fiado aparecerá aquí.'
                  : 'Las compras al crédito aparecerán aquí.',
            ),
          for (final persona in personas)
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
                          '${_pagadas ? 'pagada' : 'pendiente'}'
                          '${persona.documentos.length == 1 ? '' : 's'}',
                      ?persona.telefono,
                    ].join(' · '),
                  ),
                  trailing: Text(
                    formatMoney(_pagadas ? _abonado(persona) : persona.saldo),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          if (!_pagadas && datos.aFavor.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Text(
                'Con dinero a favor',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final f in datos.aFavor)
              if (f.nombre.toLowerCase().contains(buscado))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    onTap: () => _estado(f.contactoId, f.nombre),
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(Icons.savings_outlined),
                      title: Text(f.nombre),
                      trailing: Text(
                        formatMoney(f.saldo),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
          ],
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: BarraBusqueda(
              hint: _cobrar ? 'Buscar cliente' : 'Buscar proveedor',
              onChanged: (v) => setState(() => _busqueda = v),
              filtros: _pagadas ? 1 : 0,
              onFiltros: _filtrar,
            ),
          ),
          Expanded(child: _contenido()),
        ],
      ),
      BotonAcciones(
        modulo: widget.modulo,
        construidas: {
          _cobrar ? 'Registrar cobro' : 'Registrar pago': _elegirYAbonar,
          'Nueva deuda': _nuevaDeuda,
          'Recibir anticipo': _anticipo,
          'Ver resumen': _verResumen,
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
  final bool pagadas;
  final ValueChanged<Cuentas> onCambio;

  const _CuentaPersonaPage({
    required this.pagina,
    required this.contactoId,
    required this.inicial,
    required this.pagadas,
    required this.onCambio,
  });

  @override
  State<_CuentaPersonaPage> createState() => _CuentaPersonaPageState();
}

class _CuentaPersonaPageState extends State<_CuentaPersonaPage> {
  late Cuentas _datos = widget.inicial;

  CuentasPage get _pagina => widget.pagina;

  @override
  void initState() {
    super.initState();
    cambiosEnVivo.addListener(_ponerAlDia);
  }

  @override
  void dispose() {
    cambiosEnVivo.removeListener(_ponerAlDia);
    super.dispose();
  }

  /// Otro teléfono pudo abonar o anular algo de esta persona.
  Future<void> _ponerAlDia() async {
    try {
      final nuevas = widget.pagadas
          ? await _pagina.cuentas.pagadas(_pagina.tipo)
          : await _pagina.cuentas.pendientes(_pagina.tipo);
      if (mounted && nuevas.de(widget.contactoId) != null) {
        setState(() => _datos = nuevas);
      }
    } on ApiException {
      // Se queda lo que había.
    }
  }

  /// Muestra cómo quedó (cada cambio responde lo pendiente); si ya no queda
  /// nada de esta persona en la vista, se vuelve a la lista.
  Future<void> _aplicar(Cuentas pendientes) async {
    final nuevas = widget.pagadas
        ? await _pagina.cuentas.pagadas(_pagina.tipo)
        : pendientes;
    if (!mounted) return;

    final antes = _datos.de(widget.contactoId)?.documentos.length ?? 0;
    final ahora = nuevas.de(widget.contactoId)?.documentos.length ?? 0;
    widget.onCambio(nuevas);

    if (ahora < antes) {
      avisar(
        context,
        widget.pagadas
            ? 'Volvió a pendientes.'
            : ahora == 0
            ? 'Cuenta saldada: queda en Pagadas.'
            : 'Quedó en Pagadas.',
      );
    }
    if (ahora == 0) {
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
      if (mounted) await _aplicar(nuevas);
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
    }
  }

  Future<void> _abonar(CuentaPersona persona) async {
    final nuevas = await pedirAbono(context, pagina: _pagina, persona: persona);
    if (nuevas != null && mounted) await _aplicar(nuevas);
  }

  Future<void> _cambiar(Abono abono) async {
    final nuevas = await abrirFormulario<Cuentas>(
      context,
      titulo: 'Cambiar ${_pagina.tipo.abono}',
      builder: (_) => _FormularioAbono(pagina: _pagina, abono: abono),
    );
    if (nuevas == null || !mounted) return;

    try {
      await _aplicar(nuevas);
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
    }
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
            subtitle: widget.pagadas
                ? 'Pagado ${formatMoney(_abonado(persona))}'
                : 'Debe ${formatMoney(persona.saldo)}',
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
                if (cobrar && persona.contactoId != null && _pagina.conCredito)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: OutlinedButton.icon(
                      onPressed: () => abrirEstado(
                        context,
                        _pagina,
                        persona.contactoId!,
                        persona.nombre,
                      ),
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: const Text('Ver estado de cuenta'),
                    ),
                  ),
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
                                formatMoney(widget.pagadas ? d.total : d.saldo),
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
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (!a.deAnticipo)
                                          IconButton(
                                            tooltip: 'Cambiar $abono',
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                            ),
                                            onPressed: () => _cambiar(a),
                                          ),
                                        IconButton(
                                          tooltip: 'Anular $abono',
                                          icon: const Icon(Icons.undo),
                                          onPressed: () => _hacer(
                                            '¿Anular este $abono?',
                                            'Vuelve a quedar pendiente '
                                                '${formatMoney(a.monto)}.',
                                            () => _pagina.cuentas.anularAbono(
                                              a.id,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          if (d.manual &&
                              _pagina.puedeAbonar &&
                              !widget.pagadas)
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
      bottomNavigationBar:
          widget.pagadas || !_pagina.puedeAbonar || persona.contactoId == null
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

Future<void> abrirEstado(
  BuildContext context,
  CuentasPage pagina,
  int clienteId,
  String nombre, {
  bool anticipo = false,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => EstadoCuentaPage(
      cuentas: pagina.cuentas,
      medios: pagina.medios,
      clienteId: clienteId,
      nombre: nombre,
      puedeCobrar: pagina.puedeAbonar,
      puedeDarCredito: pagina.puedeDarCredito,
      pedirAnticipo: anticipo,
    ),
  ),
);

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

/// Registra un abono a una [persona] o corrige un [abono] ya hecho.
class _FormularioAbono extends StatefulWidget {
  final CuentasPage pagina;
  final CuentaPersona? persona;
  final Abono? abono;

  const _FormularioAbono({required this.pagina, this.persona, this.abono});

  @override
  State<_FormularioAbono> createState() => _FormularioAbonoState();
}

class _FormularioAbonoState extends State<_FormularioAbono> {
  late final _monto = TextEditingController(
    text: (widget.abono?.monto ?? widget.persona!.saldo).toStringAsFixed(2),
  );

  /// Para no abonar dos veces si se reintenta.
  final _referencia = nuevaReferencia();
  List<MedioPago>? _medios;
  MedioPago? _medio;
  String? _error;
  late bool _deCaja = widget.abono?.enEfectivo ?? true;

  /// Al corregir uno de otro turno: si la diferencia se mueve en la caja.
  bool _moverCaja = true;

  bool get _pagar => widget.pagina.tipo == TipoCuenta.pagar;

  /// Cuánto efectivo de la caja cambia con la corrección.
  double get _diferencia {
    final abono = widget.abono;
    final medio = _medio;
    if (abono == null || medio == null) return 0;

    final antes = abono.enEfectivo ? abono.monto : 0.0;
    final ahora = medio.tipo == TipoPago.efectivo && (!_pagar || _deCaja)
        ? leerNumero(_monto.text) ?? 0
        : 0.0;
    return ahora - antes;
  }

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
        _medio =
            medios.where((m) => m.id == widget.abono?.medioId).firstOrNull ??
            medios.firstOrNull;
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

    final deCaja = _pagar && _medio!.tipo == TipoPago.efectivo && _deCaja;
    final abono = widget.abono;
    final cuentas = abono == null
        ? await widget.pagina.cuentas.abonar(
            widget.pagina.tipo,
            contactoId: widget.persona!.contactoId!,
            monto: monto,
            medioId: _medio!.id,
            referencia: _referencia,
            deCaja: deCaja,
          )
        : await widget.pagina.cuentas.editarAbono(
            abono.id,
            monto: monto,
            medioId: _medio!.id,
            referencia: _referencia,
            deCaja: _pagar ? deCaja : null,
            moverCaja: _moverCaja,
          );
    if (mounted) Navigator.pop(context, cuentas);
  }

  @override
  Widget build(BuildContext context) {
    final medios = _medios;
    final abono = widget.abono;
    final diferencia = _diferencia;
    // Un cobro de más entra a la caja; un pago de más sale de ella.
    final entra = _pagar ? diferencia < 0 : diferencia > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          abono == null
              ? 'Debe ${formatMoney(widget.persona!.saldo)}'
              : 'Era ${formatMoney(abono.monto)} en ${abono.medio}',
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('abono-monto'),
          controller: _monto,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: soloDecimal,
          onChanged: (_) => setState(() {}),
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
        if (abono != null && !abono.delTurno && diferencia.abs() >= 0.005)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${entra ? 'Entran a' : 'Salen de'} la caja de ahora '
              '${formatMoney(diferencia.abs())}',
            ),
            subtitle: const Text('Apágalo si solo estaba mal anotado.'),
            value: _moverCaja,
            onChanged: (v) => setState(() => _moverCaja = v),
          ),
        const SizedBox(height: 16),
        BotonEnviar(
          texto: abono != null
              ? 'Guardar cambios'
              : _pagar
              ? 'Guardar pago'
              : 'Guardar cobro',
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
        inputFormatters: soloDecimal,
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
