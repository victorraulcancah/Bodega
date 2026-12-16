import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../data/repositorios.dart';
import '../../domain/entities/caja.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/producto.dart';
import '../../domain/entities/sesion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/logic/medidas.dart';
import '../components/components.dart';
import '../widgets/elegir_contacto.dart';

/// Las preguntas sobre los datos de la bodega que contesta el centro de ayuda.
/// Cada una es una consulta de siempre a la API: no hay IA de por medio.
enum TipoConsulta {
  compras(
    '¿Qué compró un cliente?',
    Icons.shopping_bag_outlined,
    'compras ventas cliente dia llevo',
  ),
  deuda(
    '¿Cuánto me debe un cliente?',
    Icons.request_quote_outlined,
    'deuda fiado debe cobrar saldo',
  ),
  ventasDia(
    '¿Cuánto vendí un día?',
    Icons.point_of_sale,
    'ventas total hoy ayer fecha',
  ),
  producto(
    '¿Cuánto hay de un producto y a cuánto está?',
    Icons.sell_outlined,
    'stock precio inventario queda',
  ),
  caja(
    '¿Cuánto hay en caja?',
    Icons.account_balance_wallet_outlined,
    'caja efectivo dinero plata',
  );

  const TipoConsulta(this.pregunta, this.icono, this.palabras);

  final String pregunta;
  final IconData icono;
  final String palabras;

  /// Si [usuario] puede ver lo que hace falta para contestarla.
  bool visiblePara(Usuario usuario) {
    final veClientes =
        usuario.puede('clientes.ver') || usuario.puede('ventas.crear');
    return switch (this) {
      compras => usuario.puede('ventas.ver') && veClientes,
      deuda => usuario.puede('cuentas-por-cobrar.ver') && veClientes,
      ventasDia => usuario.puede('ventas.ver'),
      producto => usuario.puede('productos.ver'),
      caja => usuario.puede('caja.ver'),
    };
  }
}

/// La pantalla que contesta una [TipoConsulta].
class ConsultaDatosPage extends StatefulWidget {
  final TipoConsulta tipo;
  final Repositorios datos;

  const ConsultaDatosPage({super.key, required this.tipo, required this.datos});

  @override
  State<ConsultaDatosPage> createState() => _ConsultaDatosPageState();
}

class _ConsultaDatosPageState extends State<ConsultaDatosPage> {
  Contacto? _cliente;
  late DateTime _dia = _hoy;
  String _busqueda = '';

  /// Lo que se está contestando; null mientras falte elegir algo.
  Future<List<Widget>>? _respuesta;

  static DateTime get _hoy {
    final ahora = DateTime.now();
    return DateTime(ahora.year, ahora.month, ahora.day);
  }

  TipoConsulta get _tipo => widget.tipo;
  Repositorios get _datos => widget.datos;

  bool get _pideCliente =>
      _tipo == TipoConsulta.compras || _tipo == TipoConsulta.deuda;
  bool get _pideDia =>
      _tipo == TipoConsulta.compras || _tipo == TipoConsulta.ventasDia;

  @override
  void initState() {
    super.initState();
    if (!_pideCliente && _tipo != TipoConsulta.producto) _contestar();
    if (_tipo == TipoConsulta.producto && _datos.catalogo.productos.isEmpty) {
      _datos.catalogo.cargar();
    }
  }

  void _contestar() {
    if (_pideCliente && _cliente == null) return;
    final respuesta = switch (_tipo) {
      TipoConsulta.compras => _compras(_cliente!, _dia),
      TipoConsulta.deuda => _deuda(_cliente!),
      TipoConsulta.ventasDia => _ventasDia(_dia),
      TipoConsulta.caja => _caja(),
      TipoConsulta.producto => null,
    };
    // Si falla antes de dibujarse, el error lo muestra el FutureBuilder.
    respuesta?.ignore();
    setState(() {
      _respuesta = respuesta;
    });
  }

  Future<void> _elegirCliente() async {
    final cliente = await elegirContacto(
      context,
      contactos: _datos.contactos,
      tipo: TipoContacto.cliente,
    );
    if (cliente == null || !mounted) return;
    _cliente = cliente;
    _contestar();
  }

  void _elegirDia(DateTime dia) {
    setState(() => _dia = dia);
    _contestar();
  }

  Future<void> _otroDia() async {
    final dia = await showDatePicker(
      context: context,
      initialDate: _dia,
      firstDate: DateTime(2020),
      lastDate: _hoy,
    );
    if (dia != null && mounted) _elegirDia(dia);
  }

  static String _fecha(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String _hora(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  String get _diaEnPalabras => switch (_hoy.difference(_dia).inDays) {
    0 => 'hoy',
    1 => 'ayer',
    _ => 'el ${_fecha(_dia)}',
  };

  Future<List<Widget>> _compras(Contacto cliente, DateTime dia) async {
    try {
      final r = await _datos.ventas.deCliente(cliente.id, dia);
      if (r.ventas.isEmpty) {
        return [
          _Titular('${cliente.nombre} no compró nada $_diaEnPalabras.'),
          const _Nota(
            'Solo salen las ventas en las que se eligió a este cliente.',
          ),
        ];
      }
      final n = r.resumen.cantidad;
      return [
        _Titular(
          '${cliente.nombre} compró ${formatMoney(r.resumen.total)} '
          'en $n ${n == 1 ? 'venta' : 'ventas'}',
        ),
        for (final v in r.ventas) _tarjetaVenta(v, conLineas: true),
      ];
    } on ApiException catch (e) {
      // Un servidor que todavía no se actualizó no conoce esta pregunta.
      if (e.estado == 404) {
        throw const ApiException(
          'Esta consulta estará lista cuando se actualice el servidor.',
        );
      }
      rethrow;
    }
  }

  Future<List<Widget>> _ventasDia(DateTime dia) async {
    final r = await _datos.ventas.listar(dia, dia);
    final n = r.resumen.cantidad;
    if (r.ventas.isEmpty) return [_Titular('No hay ventas $_diaEnPalabras.')];

    final ganancia = r.resumen.ganancia;
    return [
      _Titular(
        'Vendiste ${formatMoney(r.resumen.total)} en $n '
        '${n == 1 ? 'venta' : 'ventas'}',
      ),
      if (ganancia != null) _Nota('Ganancia: ${formatMoney(ganancia)}'),
      for (final v in r.ventas) _tarjetaVenta(v),
    ];
  }

  Widget _tarjetaVenta(Venta v, {bool conLineas = false}) {
    final anulada = v.anulada != null;
    return _Tarjeta(
      titulo: '${v.numero} · ${_hora(v.fecha)}${anulada ? ' · Anulada' : ''}',
      valor: formatMoney(v.total),
      lineas: [
        if (conLineas)
          for (final l in v.lineas)
            '${textoCantidad(l.cantidad.abs())} × ${l.producto} '
                '(${l.presentacion})'
                '${l.importe == null ? '' : ': ${formatMoney(l.importe!.abs())}'}',
        if (!conLineas) ?v.cliente,
        v.medio,
      ],
    );
  }

  Future<List<Widget>> _deuda(Contacto cliente) async {
    final cuentas = await _datos.cuentas.pendientes(TipoCuenta.cobrar);
    final suyas = [
      for (final p in cuentas.personas)
        if (p.contactoId == cliente.id) p,
    ];
    if (suyas.isEmpty) return [_Titular('${cliente.nombre} no te debe nada.')];

    final persona = suyas.first;
    return [
      _Titular('${cliente.nombre} te debe ${formatMoney(persona.saldo)}'),
      for (final d in persona.documentos)
        _Tarjeta(
          titulo: d.concepto,
          valor: formatMoney(d.saldo),
          lineas: [_fecha(d.fecha)],
        ),
    ];
  }

  Future<List<Widget>> _caja() async {
    final repo = _datos.caja;
    await repo.cargar();
    if (repo.error case final error?) throw ApiException(error);
    final Caja? caja = repo.actual;
    if (caja == null || !caja.abierta) {
      return const [_Titular('La caja está cerrada.')];
    }

    return [
      _Titular('Debe haber ${formatMoney(caja.esperado)} en efectivo'),
      _Tarjeta(titulo: 'Con lo que abriste', valor: formatMoney(caja.apertura)),
      for (final c in caja.cobros)
        _Tarjeta(titulo: 'Cobrado en ${c.nombre}', valor: formatMoney(c.total)),
      if (caja.ingresos > 0)
        _Tarjeta(titulo: 'Ingresos', valor: formatMoney(caja.ingresos)),
      if (caja.egresos > 0)
        _Tarjeta(titulo: 'Egresos', valor: formatMoney(caja.egresos)),
    ];
  }

  List<Widget> _productos() {
    final palabras = _busqueda.trim().toLowerCase().split(RegExp(r'\s+'));
    bool coincide(Producto p) {
      final texto = '${p.nombre} ${p.marca ?? ''}'.toLowerCase();
      return palabras.every(texto.contains);
    }

    final hallados = [
      for (final p in _datos.catalogo.productos)
        if (_busqueda.trim().isNotEmpty && coincide(p)) p,
    ];
    if (_busqueda.trim().isEmpty) {
      return const [_Nota('Escribe el nombre, por ejemplo: arroz')];
    }
    if (hallados.isEmpty) {
      return [_Titular('No encontré ningún producto con "$_busqueda".')];
    }

    return [
      for (final p in hallados)
        _Tarjeta(
          titulo: p.nombre,
          lineas: [
            'Hay: ${describirStock(p)}',
            for (final x in p.presentaciones)
              if (x.precioVenta > 0)
                '${x.nombre}: ${formatMoney(x.precioVenta)}',
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: _tipo.icono,
            title: 'Consultar',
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
                Text(
                  _tipo.pregunta,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                if (_pideCliente)
                  OutlinedButton.icon(
                    onPressed: _elegirCliente,
                    icon: const Icon(Icons.person_search),
                    label: Text(_cliente?.nombre ?? 'Elegir cliente'),
                  ),
                if (_pideDia)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Hoy'),
                          selected: _dia == _hoy,
                          onSelected: (_) => _elegirDia(_hoy),
                        ),
                        ChoiceChip(
                          label: const Text('Ayer'),
                          selected: _hoy.difference(_dia).inDays == 1,
                          onSelected: (_) => _elegirDia(
                            DateTime(_hoy.year, _hoy.month, _hoy.day - 1),
                          ),
                        ),
                        ChoiceChip(
                          label: Text(
                            _hoy.difference(_dia).inDays > 1
                                ? _fecha(_dia)
                                : 'Otro día',
                          ),
                          selected: _hoy.difference(_dia).inDays > 1,
                          onSelected: (_) => _otroDia(),
                        ),
                      ],
                    ),
                  ),
                if (_tipo == TipoConsulta.producto) ...[
                  TextField(
                    key: const Key('consulta-producto'),
                    autofocus: true,
                    onChanged: (v) => setState(() => _busqueda = v),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Nombre del producto',
                    ),
                  ),
                  ListenableBuilder(
                    listenable: _datos.catalogo,
                    builder: (context, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _productos(),
                    ),
                  ),
                ],
                if (_respuesta != null)
                  FutureBuilder<List<Widget>>(
                    future: _respuesta,
                    builder: (context, foto) {
                      if (foto.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (foto.error case final error?) {
                        return Column(
                          children: [
                            _Titular(
                              error is ApiException
                                  ? error.mensaje
                                  : 'No se pudo consultar.',
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              onPressed: _contestar,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: foto.data!,
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Titular extends StatelessWidget {
  final String texto;

  const _Titular(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(
      texto,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w800),
    ),
  );
}

class _Nota extends StatelessWidget {
  final String texto;

  const _Nota(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Text(texto, style: Theme.of(context).textTheme.bodySmall),
  );
}

class _Tarjeta extends StatelessWidget {
  final String titulo;
  final String? valor;
  final List<String> lineas;

  const _Tarjeta({required this.titulo, this.valor, this.lineas = const []});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text(
                  titulo,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (valor != null)
                  Text(
                    valor!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
              ],
            ),
            for (final linea in lineas)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(linea, style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}
