import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/format.dart';
import '../../core/utils/referencia.dart';
import '../../domain/entities/caja.dart';
import '../../domain/repositories/caja_repository.dart';
import 'boton_enviar.dart';
import 'hoja_formulario.dart';
import 'numeros.dart';
import 'resumen_caja.dart';

/// Pide con cuánto se abre la caja. Devuelve true si se abrió.
Future<bool?> pedirApertura(BuildContext context, CajaRepository caja) =>
    abrirFormulario<bool>(
      context,
      titulo: 'Abrir caja',
      builder: (_) => _Apertura(caja),
    );

/// Anota un ingreso o egreso de efectivo. Devuelve true si se guardó.
Future<bool?> pedirMovimiento(
  BuildContext context,
  CajaRepository caja, {
  required int cajaId,
  required TipoCaja tipo,
}) => abrirFormulario<bool>(
  context,
  titulo: 'Registrar ${tipo.nombre.toLowerCase()}',
  builder: (_) => _Movimiento(caja, cajaId, tipo),
);

/// Cuenta el efectivo y cierra. Devuelve el turno cerrado.
Future<Caja?> pedirCierre(
  BuildContext context,
  CajaRepository caja,
  Caja abierta,
) => abrirFormulario<Caja>(
  context,
  titulo: 'Cerrar caja',
  builder: (_) => _Cierre(caja, abierta),
);

/// El monto escrito, o el aviso de que falta.
double _monto(TextEditingController control, {bool permiteCero = false}) {
  final valor = leerNumero(control.text);
  if (valor == null || valor < 0 || (valor == 0 && !permiteCero)) {
    throw const ApiException('Escribe un monto válido.');
  }
  return valor;
}

Widget _campoMonto(
  String clave,
  TextEditingController control,
  String etiqueta, {
  ValueChanged<String>? onChanged,
}) => TextField(
  key: Key(clave),
  controller: control,
  autofocus: true,
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  inputFormatters: soloDecimal,
  onChanged: onChanged,
  decoration: InputDecoration(labelText: etiqueta, prefixText: 'S/ '),
);

class _Apertura extends StatefulWidget {
  final CajaRepository caja;

  const _Apertura(this.caja);

  @override
  State<_Apertura> createState() => _AperturaState();
}

class _AperturaState extends State<_Apertura> {
  final _control = TextEditingController();

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _campoMonto('caja-monto', _control, '¿Con cuánto efectivo empiezas?'),
      const SizedBox(height: 16),
      BotonEnviar(
        texto: 'Abrir caja',
        enviar: () async {
          await widget.caja.abrir(_monto(_control, permiteCero: true));
          if (context.mounted) Navigator.pop(context, true);
        },
      ),
    ],
  );
}

class _Movimiento extends StatefulWidget {
  final CajaRepository caja;
  final int cajaId;
  final TipoCaja tipo;

  const _Movimiento(this.caja, this.cajaId, this.tipo);

  @override
  State<_Movimiento> createState() => _MovimientoState();
}

class _MovimientoState extends State<_Movimiento> {
  final _control = TextEditingController();
  final _motivo = TextEditingController();

  /// Para no anotarlo dos veces al reintentar.
  final _referencia = nuevaReferencia();

  @override
  void dispose() {
    _control.dispose();
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ejemplos = widget.tipo == TipoCaja.ingreso
        ? ['Sencillo', 'Cobro de fiado']
        : ['Pago a proveedor', 'Servicios', 'Retiro del dueño'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _campoMonto('caja-monto', _control, 'Monto'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('caja-motivo'),
          controller: _motivo,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Motivo'),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final texto in ejemplos)
              ActionChip(
                label: Text(texto),
                onPressed: () => _motivo.text = texto,
              ),
          ],
        ),
        const SizedBox(height: 16),
        BotonEnviar(
          texto: 'Guardar',
          enviar: () async {
            final monto = _monto(_control);
            final motivo = _motivo.text.trim();
            if (motivo.isEmpty) {
              throw const ApiException('Escribe el motivo.');
            }
            await widget.caja.mover(
              widget.cajaId,
              widget.tipo,
              monto,
              motivo,
              referencia: _referencia,
            );
            if (context.mounted) Navigator.pop(context, true);
          },
        ),
      ],
    );
  }
}

class _Cierre extends StatefulWidget {
  final CajaRepository caja;
  final Caja abierta;

  const _Cierre(this.caja, this.abierta);

  @override
  State<_Cierre> createState() => _CierreState();
}

class _CierreState extends State<_Cierre> {
  final _control = TextEditingController();
  final _observacion = TextEditingController();

  @override
  void dispose() {
    _control.dispose();
    _observacion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contado = leerNumero(_control.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Debería haber ${formatMoney(widget.abierta.esperado)}'),
        const SizedBox(height: 12),
        _campoMonto(
          'caja-contado',
          _control,
          'Cuenta el efectivo: ¿cuánto hay?',
          onChanged: (_) => setState(() {}),
        ),
        if (contado != null) ...[
          const SizedBox(height: 8),
          Text(
            textoDiferencia(contado - widget.abierta.esperado),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          key: const Key('caja-observacion'),
          controller: _observacion,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Observación (opcional)',
          ),
        ),
        const SizedBox(height: 16),
        BotonEnviar(
          texto: 'Cerrar caja',
          enviar: () async {
            final texto = _observacion.text.trim();
            final cerrada = await widget.caja.cerrar(
              widget.abierta.id,
              _monto(_control, permiteCero: true),
              observacion: texto.isEmpty ? null : texto,
            );
            if (context.mounted) Navigator.pop(context, cerrada);
          },
        ),
      ],
    );
  }
}
