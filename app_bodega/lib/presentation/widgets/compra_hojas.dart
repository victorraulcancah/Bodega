import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../core/utils/referencia.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/compras_repository.dart';
import '../../domain/repositories/medios_pago_repository.dart';
import 'boton_enviar.dart';
import 'hoja_formulario.dart';
import 'numeros.dart';

/// En qué va la compra, de un vistazo.
class EtiquetaEstado extends StatelessWidget {
  final EstadoCompra estado;

  const EtiquetaEstado(this.estado, {super.key});

  @override
  Widget build(BuildContext context) {
    final color = switch (estado) {
      EstadoCompra.porRecibir => const Color(0xFFD97706),
      EstadoCompra.parcial => const Color(0xFF0E90C7),
      EstadoCompra.recibida => const Color(0xFF15803D),
      EstadoCompra.incompleta => const Color(0xFF7C3AED),
      EstadoCompra.anulada => Theme.of(context).colorScheme.error,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        estado.nombre,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Cuánto llegó de cada cosa. Devuelve la compra ya actualizada.
Future<Compra?> abrirRecepcion(
  BuildContext context,
  ComprasRepository compras,
  Compra compra,
) => abrirFormulario<Compra>(
  context,
  titulo: '¿Cuánto llegó?',
  builder: (_) => _Cantidades(
    explicacion:
        'Si llegó todo, confirma. Si llegó una parte, cambia la cantidad; '
        'pon 0 en lo que no vino. El resto queda pendiente.',
    boton: 'Confirmar recepción',
    filas: [
      for (final l in compra.porRecibir ?? <LineaPorRecibir>[])
        (
          id: l.indice,
          nombre: '${l.producto} · ${l.presentacion}',
          maximo: l.cantidad,
          inicial: l.cantidad,
        ),
    ],
    enviar: (referencia, _, cantidades) => compras.recibir(
      compra.id,
      referencia: referencia,
      cantidades: cantidades,
    ),
  ),
);

/// Qué se le devuelve al proveedor de lo que ya había llegado.
Future<Compra?> abrirDevolucion(
  BuildContext context,
  ComprasRepository compras,
  Compra compra,
) => abrirFormulario<Compra>(
  context,
  titulo: 'Devolver al proveedor',
  builder: (_) => _Cantidades(
    explicacion:
        'Escribe cuánto devuelves. Sale de tu stock. Primero baja lo que le '
        'debes y, si ya se lo pagaste, queda anotado que te tiene que devolver '
        'la plata.',
    boton: 'Confirmar devolución',
    pideMotivo: true,
    filas: [
      for (final l in compra.devolvible)
        (
          id: l.id,
          nombre: '${l.producto} · ${l.presentacion}',
          maximo: l.cantidad,
          inicial: 0,
        ),
    ],
    enviar: (referencia, motivo, cantidades) => compras.devolver(
      compra.id,
      referencia: referencia,
      motivo: motivo,
      cantidades: cantidades,
    ),
  ),
);

/// Cerrar la compra con lo que llegó.
Future<Compra?> abrirCierre(
  BuildContext context,
  ComprasRepository compras,
  Compra compra,
) => abrirFormulario<Compra>(
  context,
  titulo: 'Ya no va a llegar el resto',
  builder: (_) => _Cantidades(
    explicacion:
        'La compra se cierra con lo que llegó. Lo que falta primero se resta '
        'de lo que le debes y, si ya se lo pagaste, queda anotado que te tiene '
        'que devolver la plata.',
    boton: 'Cerrar la compra',
    pideMotivo: true,
    filas: const [],
    enviar: (_, motivo, _) => compras.finalizar(compra.id, motivo),
  ),
);

typedef _Fila = ({int id, String nombre, double maximo, double inicial});

class _Cantidades extends StatefulWidget {
  final String explicacion;
  final String boton;
  final bool pideMotivo;
  final List<_Fila> filas;
  final Future<Compra> Function(
    String referencia,
    String motivo,
    Map<int, double> cantidades,
  )
  enviar;

  const _Cantidades({
    required this.explicacion,
    required this.boton,
    required this.filas,
    required this.enviar,
    this.pideMotivo = false,
  });

  @override
  State<_Cantidades> createState() => _CantidadesState();
}

class _CantidadesState extends State<_Cantidades> {
  final _motivo = TextEditingController();
  late final Map<int, TextEditingController> _campos = {
    for (final f in widget.filas)
      f.id: TextEditingController(text: formatQuantity(f.inicial)),
  };

  /// Para que un reintento no se guarde dos veces.
  String _referencia = nuevaReferencia();

  void _cambio() => _referencia = nuevaReferencia();

  @override
  void dispose() {
    _motivo.dispose();
    for (final campo in _campos.values) {
      campo.dispose();
    }
    super.dispose();
  }

  Future<void> _enviar() async {
    final cantidades = <int, double>{};
    for (final f in widget.filas) {
      final cantidad = leerNumero(_campos[f.id]!.text) ?? 0;
      if (cantidad > f.maximo) {
        throw ApiException(
          '${f.nombre}: como máximo ${formatQuantity(f.maximo)}.',
        );
      }
      if (cantidad > 0) cantidades[f.id] = cantidad;
    }
    if (widget.filas.isNotEmpty && cantidades.isEmpty) {
      throw const ApiException('Escribe la cantidad de al menos un producto.');
    }

    final motivo = _motivo.text.trim();
    if (widget.pideMotivo && motivo.isEmpty) {
      throw const ApiException('Escribe el motivo.');
    }

    final compra = await widget.enviar(_referencia, motivo, cantidades);
    if (mounted) Navigator.pop(context, compra);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(widget.explicacion),
      for (final f in widget.filas)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.nombre,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'de ${formatQuantity(f.maximo)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 96,
                child: TextField(
                  key: Key('cantidad-${f.id}'),
                  controller: _campos[f.id],
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: soloDecimal,
                  onChanged: (_) => _cambio(),
                ),
              ),
            ],
          ),
        ),
      if (widget.pideMotivo) ...[
        const SizedBox(height: 14),
        TextField(
          key: const Key('motivo'),
          controller: _motivo,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 150,
          decoration: const InputDecoration(labelText: 'Motivo', counterText: ''),
          onChanged: (_) => _cambio(),
        ),
      ],
      const SizedBox(height: 16),
      BotonEnviar(texto: widget.boton, enviar: _enviar),
    ],
  );
}

/// Anotar que el proveedor ya devolvió la plata.
Future<Compra?> abrirReembolso(
  BuildContext context,
  ComprasRepository compras,
  MediosPagoRepository medios,
  Compra compra,
) => abrirFormulario<Compra>(
  context,
  titulo: 'Ya me devolvió la plata',
  builder: (_) => _Reembolso(compras: compras, medios: medios, compra: compra),
);

class _Reembolso extends StatefulWidget {
  final ComprasRepository compras;
  final MediosPagoRepository medios;
  final Compra compra;

  const _Reembolso({
    required this.compras,
    required this.medios,
    required this.compra,
  });

  @override
  State<_Reembolso> createState() => _ReembolsoState();
}

class _ReembolsoState extends State<_Reembolso> {
  List<MedioPago> _medios = const [];
  MedioPago? _medio;
  bool _aCaja = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final medios = await widget.medios.listar();
      if (!mounted) return;
      setState(
        () => _medios = [
          for (final m in medios)
            if (m.tipo != TipoPago.credito) m,
        ],
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _enviar() async {
    final medio = _medio;
    if (medio == null) throw const ApiException('Elige cómo te lo devolvió.');

    final compra = await widget.compras.reembolso(
      widget.compra.id,
      medioId: medio.id,
      aCaja: medio.tipo == TipoPago.efectivo && _aCaja,
    );
    if (mounted) Navigator.pop(context, compra);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Te devuelve ${formatMoney(widget.compra.dinero?.porDevolverte ?? 0)}.',
      ),
      const SizedBox(height: 12),
      if (_error != null) Text(_error!),
      InputDecorator(
        decoration: const InputDecoration(
          labelText: '¿Cómo te lo devolvió?',
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            key: const Key('reembolso-medio'),
            isExpanded: true,
            value: _medio?.id,
            hint: const Text('Elige'),
            items: [
              for (final m in _medios)
                DropdownMenuItem(value: m.id, child: Text(m.nombre)),
            ],
            onChanged: (id) => setState(
              () => _medio = _medios.where((m) => m.id == id).firstOrNull,
            ),
          ),
        ),
      ),
      if (_medio?.tipo == TipoPago.efectivo)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('El dinero entra a la caja'),
          value: _aCaja,
          onChanged: (v) => setState(() => _aCaja = v),
        ),
      const SizedBox(height: 16),
      BotonEnviar(texto: 'Guardar', enviar: _enviar),
    ],
  );
}
