import 'package:flutter/material.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/repositories/contactos_repository.dart';
import '../../domain/repositories/cuentas_repository.dart';
import '../../domain/repositories/medios_pago_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/elegir_contacto.dart';
import 'estado_cuenta_page.dart';

/// Un cliente con lo que debe o tiene a favor.
typedef _Saldo = ({
  int id,
  String nombre,
  String? documento,
  double deuda,
  double aFavor,
});

typedef _Datos = ({List<_Saldo> clientes, double deuda, double aFavor});

enum _Filtro { todos, deben, aFavor }

/// Los saldos de todos los clientes: se elige uno para ver su estado de cuenta,
/// sus anticipos y su línea de crédito.
class EstadosCuentaPage extends StatefulWidget {
  final AppModulo modulo;
  final CuentasRepository cuentas;
  final ContactosRepository contactos;
  final MediosPagoRepository medios;

  /// Recibir anticipos y devolverlos.
  final bool puedeCobrar;
  final bool puedeDarCredito;

  const EstadosCuentaPage({
    super.key,
    required this.modulo,
    required this.cuentas,
    required this.contactos,
    required this.medios,
    required this.puedeCobrar,
    required this.puedeDarCredito,
  });

  @override
  State<EstadosCuentaPage> createState() => _EstadosCuentaPageState();
}

class _EstadosCuentaPageState extends State<EstadosCuentaPage> {
  final _lista = GlobalKey<DatosRemotosState<_Datos>>();
  String _busqueda = '';
  _Filtro _filtro = _Filtro.todos;

  Future<_Datos> _cargar() async {
    final (clientes, cuentas) = await (
      widget.contactos.listar(TipoContacto.cliente),
      widget.cuentas.pendientes(TipoCuenta.cobrar),
    ).wait;

    final saldos = <int, _Saldo>{
      for (final c in clientes)
        c.id: (
          id: c.id,
          nombre: c.nombre,
          documento: c.documento,
          deuda: 0,
          aFavor: 0,
        ),
    };
    // Quien tiene saldo sale aunque ya no esté en la lista de clientes.
    void anotar(int id, String nombre, {double deuda = 0, double aFavor = 0}) {
      final antes = saldos[id];
      saldos[id] = (
        id: id,
        nombre: antes?.nombre ?? nombre,
        documento: antes?.documento,
        deuda: (antes?.deuda ?? 0) + deuda,
        aFavor: (antes?.aFavor ?? 0) + aFavor,
      );
    }

    for (final p in cuentas.personas) {
      if (p.contactoId case final id?) anotar(id, p.nombre, deuda: p.saldo);
    }
    for (final f in cuentas.aFavor) {
      anotar(f.contactoId, f.nombre, aFavor: f.saldo);
    }

    return (
      clientes: saldos.values.toList()
        ..sort(
          (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
        ),
      deuda: cuentas.total,
      aFavor: cuentas.aFavor.fold(0.0, (suma, f) => suma + f.saldo),
    );
  }

  Future<void> _ver(
    int id,
    String nombre, {
    bool anticipo = false,
    bool linea = false,
  }) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EstadoCuentaPage(
          cuentas: widget.cuentas,
          medios: widget.medios,
          clienteId: id,
          nombre: nombre,
          puedeCobrar: widget.puedeCobrar,
          puedeDarCredito: widget.puedeDarCredito,
          pedirAnticipo: anticipo,
          pedirLinea: linea,
        ),
      ),
    );
    if (mounted) await _lista.currentState?.recargar();
  }

  /// Desde "Acciones": se elige al cliente y se abre lo que se quería hacer.
  Future<void> _elegir({bool linea = false}) async {
    final cliente = await elegirContacto(
      context,
      contactos: widget.contactos,
      tipo: TipoContacto.cliente,
      puedeCrear: true,
    );
    if (cliente != null && mounted) {
      await _ver(cliente.id, cliente.nombre, anticipo: !linea, linea: linea);
    }
  }

  bool _entra(_Saldo c) {
    final buscado = _busqueda.trim().toLowerCase();
    final coincide =
        c.nombre.toLowerCase().contains(buscado) ||
        (c.documento ?? '').contains(buscado);

    return coincide &&
        switch (_filtro) {
          _Filtro.todos => true,
          _Filtro.deben => c.deuda > 0,
          _Filtro.aFavor => c.aFavor > 0,
        };
  }

  Widget _fila(_Saldo c) {
    final theme = Theme.of(context);
    final (texto, color) = c.aFavor > 0
        ? ('A favor ${formatMoney(c.aFavor)}', theme.colorScheme.primary)
        : c.deuda > 0
        ? ('Debe ${formatMoney(c.deuda)}', theme.colorScheme.error)
        : ('Sin saldo', theme.colorScheme.onSurfaceVariant);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => _ver(c.id, c.nombre),
        padding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          // Con letra grande el saldo pasa abajo del nombre si no entra.
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(c.nombre, style: theme.textTheme.titleMedium),
                  if (c.documento != null)
                    Text(c.documento!, style: theme.textTheme.bodySmall),
                ],
              ),
              Text(
                texto,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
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
            child: TextField(
              onChanged: (v) => setState(() => _busqueda = v),
              decoration: const InputDecoration(
                hintText: 'Buscar cliente por nombre o documento',
                prefixIcon: Icon(Icons.search),
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                children: [
                  for (final (filtro, nombre) in const [
                    (_Filtro.todos, 'Todos'),
                    (_Filtro.deben, 'Deben'),
                    (_Filtro.aFavor, 'A favor'),
                  ])
                    ChoiceChip(
                      label: Text(nombre),
                      selected: _filtro == filtro,
                      onSelected: (_) => setState(() => _filtro = filtro),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: DatosRemotos<_Datos>(
              key: _lista,
              cargar: _cargar,
              builder: (context, datos, recargar) {
                final visibles = datos.clientes.where(_entra).toList();

                return RefreshIndicator(
                  onRefresh: recargar,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                        child: Text(
                          'Te deben ${formatMoney(datos.deuda)} · '
                          'a favor de clientes ${formatMoney(datos.aFavor)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      if (visibles.isEmpty)
                        AppEmptyState(
                          icon: widget.modulo.icono,
                          title: datos.clientes.isEmpty
                              ? 'Todavía no hay clientes'
                              : 'Nadie coincide',
                          message: datos.clientes.isEmpty
                              ? 'Crea uno desde "Recibir anticipo".'
                              : 'Prueba con otro filtro o nombre.',
                        ),
                      for (final c in visibles) _fila(c),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      BotonAcciones(
        modulo: widget.modulo,
        construidas: {
          'Recibir anticipo': _elegir,
          'Línea de crédito': () => _elegir(linea: true),
        },
      ),
    ],
  );
}
