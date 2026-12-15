import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/format.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/venta.dart';
import '../../domain/repositories/ventas_repository.dart';
import 'boton_enviar.dart';
import 'campo_documento.dart';
import 'hoja_formulario.dart';

/// En cuántos días suele pagarse lo fiado.
const _plazos = [7, 15, 30];

/// Lo que se va escribiendo del cliente de una boleta o factura.
class ClienteControl {
  ClienteControl([DatosComprobante? inicial])
    : documento = TextEditingController(text: inicial?.documento),
      nombre = TextEditingController(text: inicial?.nombre),
      direccion = TextEditingController(text: inicial?.direccion),
      vence = inicial?.vence;

  final TextEditingController documento;
  final TextEditingController nombre;
  final TextEditingController direccion;
  DateTime? vence;

  /// [fiado] dice si la venta se debe: solo entonces la factura lleva fecha.
  /// Sin [conNombre] manda el que ya se anotó como deudor.
  DatosComprobante datos(
    TipoComprobante tipo, {
    required bool fiado,
    bool conNombre = true,
  }) {
    final factura = tipo == TipoComprobante.factura;

    return DatosComprobante(
      tipo,
      documento: documento.text.trim(),
      nombre: conNombre ? nombre.text.trim() : '',
      direccion: factura ? direccion.text.trim() : '',
      vence: factura && fiado ? vence : null,
    );
  }

  /// Lo que falta escribir. Lo demás lo revisa el servidor.
  String? falta(TipoComprobante tipo, {required bool fiado}) {
    if (tipo != TipoComprobante.factura) return null;
    if (documento.text.trim().isEmpty) return 'Escribe el RUC del cliente.';
    if (nombre.text.trim().isEmpty) return 'Escribe la razón social.';
    if (fiado && vence == null) return 'Elige en cuánto tiempo pagará.';
    return null;
  }

  void dispose() {
    documento.dispose();
    nombre.dispose();
    direccion.dispose();
  }
}

/// Los datos del cliente según el comprobante elegido.
class CamposComprobante extends StatelessWidget {
  final TipoComprobante tipo;
  final ClienteControl cliente;
  final double total;
  final bool fiado;
  final SituacionFacturacion situacion;

  /// false cuando el nombre ya se escribe en otro campo.
  final bool conNombre;
  final VoidCallback onCambio;

  const CamposComprobante({
    super.key,
    required this.tipo,
    required this.cliente,
    required this.total,
    required this.fiado,
    required this.situacion,
    required this.onCambio,
    this.conNombre = true,
  });

  Widget _campo(String clave, TextEditingController control, String etiqueta) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          key: Key(clave),
          controller: control,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => onCambio(),
          decoration: InputDecoration(labelText: etiqueta),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final factura = tipo == TipoComprobante.factura;
    final limite = situacion.exigeClienteDesde;
    final exige = !factura && limite != null && total >= limite;
    final opcional = factura || exige ? '' : ' (opcional)';
    final vence = cliente.vence;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (situacion.pruebas)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'SUNAT en modo de pruebas: el comprobante no tiene validez.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        if (exige)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Desde ${formatMoney(limite)} la boleta debe identificar al '
              'cliente.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        // La factura solo es para quien tiene RUC; la boleta puede salir sin
        // datos, a nombre de "CLIENTES VARIOS", mientras no pase del límite.
        if (factura)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'La factura es solo para clientes con RUC. Para quien no lo '
              'tenga, usa boleta.',
              style: theme.textTheme.bodySmall,
            ),
          )
        else if (!exige)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Si no escribes nada, sale a nombre de "CLIENTES VARIOS".',
              style: theme.textTheme.bodySmall,
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: CampoDocumento(
            campo: const Key('comprobante-documento'),
            control: cliente.documento,
            etiqueta: factura ? 'RUC' : 'DNI$opcional',
            onCambio: onCambio,
            onEncontrado: (datos) {
              cliente.nombre.text = datos.nombre;
              final direccion = datos.direccion;
              if (direccion != null) cliente.direccion.text = direccion;
              onCambio();
            },
          ),
        ),
        if (conNombre)
          _campo(
            'comprobante-nombre',
            cliente.nombre,
            factura ? 'Razón social' : 'Nombre$opcional',
          ),
        if (factura)
          _campo(
            'comprobante-direccion',
            cliente.direccion,
            'Dirección (opcional)',
          ),
        if (factura && fiado) ...[
          Text(
            vence == null
                ? '¿En cuánto tiempo pagará?'
                : 'Paga el ${DateFormat('dd/MM/yyyy').format(vence)}',
            style: theme.textTheme.titleSmall,
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final dias in _plazos)
                ChoiceChip(
                  label: Text('$dias días'),
                  selected: vence == _en(dias),
                  onSelected: (_) {
                    cliente.vence = _en(dias);
                    onCambio();
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }

  static DateTime _en(int dias) {
    final hoy = DateTime.now();
    return DateTime(hoy.year, hoy.month, hoy.day + dias);
  }
}

/// Hoja para sacar la boleta o factura de una venta ya cobrada. Devuelve la
/// venta con su comprobante, o null si se cierra.
Future<Venta?> pedirComprobante(
  BuildContext context, {
  required VentasRepository ventas,
  required Venta venta,
  required SituacionFacturacion situacion,
}) => abrirFormulario<Venta>(
  context,
  titulo: 'Emitir comprobante',
  builder: (_) =>
      _FormularioEmitir(ventas: ventas, venta: venta, situacion: situacion),
);

class _FormularioEmitir extends StatefulWidget {
  final VentasRepository ventas;
  final Venta venta;
  final SituacionFacturacion situacion;

  const _FormularioEmitir({
    required this.ventas,
    required this.venta,
    required this.situacion,
  });

  @override
  State<_FormularioEmitir> createState() => _FormularioEmitirState();
}

class _FormularioEmitirState extends State<_FormularioEmitir> {
  TipoComprobante _tipo = TipoComprobante.boleta;

  /// En lo fiado ya se sabe quién se lo llevó.
  late final _cliente = ClienteControl(
    DatosComprobante(_tipo, nombre: widget.venta.cliente ?? ''),
  );

  @override
  void dispose() {
    _cliente.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fiado = widget.venta.tipo == TipoPago.credito;
    final falta = _cliente.falta(_tipo, fiado: fiado);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final tipo in TipoComprobante.deVenta)
              ChoiceChip(
                label: Text(tipo.nombre),
                selected: _tipo == tipo,
                onSelected: (_) => setState(() => _tipo = tipo),
              ),
          ],
        ),
        const SizedBox(height: 12),
        CamposComprobante(
          tipo: _tipo,
          cliente: _cliente,
          total: widget.venta.total,
          fiado: fiado,
          situacion: widget.situacion,
          onCambio: () => setState(() {}),
        ),
        if (falta != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(falta),
          ),
        BotonEnviar(
          texto: 'Emitir ${_tipo.nombre.toLowerCase()}',
          enviar: falta != null
              ? null
              : () async {
                  final venta = await widget.ventas.facturar(
                    widget.venta.id,
                    _cliente.datos(_tipo, fiado: fiado),
                  );
                  if (context.mounted) Navigator.pop(context, venta);
                },
        ),
      ],
    );
  }
}
