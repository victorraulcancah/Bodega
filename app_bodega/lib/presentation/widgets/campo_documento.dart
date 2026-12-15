import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/repositories/consulta_repository.dart';
import 'numeros.dart';

/// Deja la consulta de DNI y RUC al alcance de cualquier formulario.
class ConsultaScope extends InheritedWidget {
  /// null: no hay consulta y todo se escribe a mano.
  final ConsultaRepository? consulta;

  const ConsultaScope({super.key, this.consulta, required super.child});

  static ConsultaRepository? de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ConsultaScope>()?.consulta;

  @override
  bool updateShouldNotify(ConsultaScope anterior) =>
      consulta != anterior.consulta;
}

/// El DNI o RUC con su lupa: al tocarla llena los demás datos.
class CampoDocumento extends StatefulWidget {
  /// La llave del campo de texto.
  final Key? campo;
  final TextEditingController control;
  final String etiqueta;
  final ValueChanged<DatosDocumento> onEncontrado;
  final VoidCallback? onCambio;

  /// Ya no se puede cambiar.
  final bool fijo;

  const CampoDocumento({
    super.key,
    this.campo,
    required this.control,
    required this.etiqueta,
    required this.onEncontrado,
    this.onCambio,
    this.fijo = false,
  });

  @override
  State<CampoDocumento> createState() => _CampoDocumentoState();
}

class _CampoDocumentoState extends State<CampoDocumento> {
  bool _buscando = false;

  /// El número al que se refiere el aviso de abajo.
  String? _consultado;
  String? _situacion;
  String? _error;

  static final _completo = RegExp(r'^(\d{8}|\d{11})$');

  Future<void> _buscar(ConsultaRepository consulta) async {
    final numero = widget.control.text.trim();
    if (_buscando || !_completo.hasMatch(numero)) return;

    setState(() {
      _buscando = true;
      _consultado = null;
    });
    DatosDocumento? datos;
    String? error;
    try {
      datos = await consulta.consultar(numero);
    } on ApiException catch (e) {
      error = e.mensaje;
    }
    if (!mounted) return;

    // Si mientras tanto se escribió otro número, la respuesta ya no sirve.
    final vigente = widget.control.text.trim() == numero;
    setState(() {
      _buscando = false;
      if (!vigente) return;
      _consultado = numero;
      _situacion = datos?.situacion;
      _error = error;
    });
    if (vigente && datos != null) widget.onEncontrado(datos);
  }

  @override
  Widget build(BuildContext context) {
    final consulta = widget.fijo ? null : ConsultaScope.de(context);

    return ValueListenableBuilder(
      valueListenable: widget.control,
      builder: (context, valor, _) {
        final numero = valor.text.trim();
        final avisar = _consultado == numero;

        return TextField(
          key: widget.campo,
          controller: widget.control,
          readOnly: widget.fijo,
          keyboardType: TextInputType.number,
          inputFormatters: soloDigitos(11),
          textInputAction: consulta == null ? null : TextInputAction.search,
          onChanged: (_) => widget.onCambio?.call(),
          onSubmitted: consulta == null ? null : (_) => _buscar(consulta),
          decoration: InputDecoration(
            labelText: widget.etiqueta,
            helperText: avisar ? _situacion : null,
            errorText: avisar ? _error : null,
            errorMaxLines: 3,
            suffixIcon: consulta == null
                ? null
                : _buscando
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    tooltip: 'Buscar DNI o RUC',
                    icon: const Icon(Icons.search),
                    onPressed: _completo.hasMatch(numero)
                        ? () => _buscar(consulta)
                        : null,
                  ),
          ),
        );
      },
    );
  }
}
