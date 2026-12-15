import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/facturacion.dart';

/// Departamento, provincia y distrito elegidos de una lista. Lo que se guarda
/// es el código de ubigeo del distrito, en [ubigeo].
class SelectorUbigeo extends StatefulWidget {
  final Future<List<Distrito>> Function() cargar;
  final TextEditingController ubigeo;

  const SelectorUbigeo({super.key, required this.cargar, required this.ubigeo});

  @override
  State<SelectorUbigeo> createState() => _SelectorUbigeoState();
}

class _SelectorUbigeoState extends State<SelectorUbigeo> {
  List<Distrito>? _todos;
  String? _error;
  String? _departamento;
  String? _provincia;

  @override
  void initState() {
    super.initState();
    widget.ubigeo.addListener(_seguir);
    _cargar();
  }

  @override
  void dispose() {
    widget.ubigeo.removeListener(_seguir);
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final todos = await widget.cargar();
      if (!mounted) return;
      setState(() => _todos = todos);
      _seguir();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Distrito? get _elegido {
    for (final d in _todos ?? const <Distrito>[]) {
      if (d.codigo == widget.ubigeo.text) return d;
    }
    return null;
  }

  /// El código puede llegar de fuera: de lo ya guardado o de la consulta del RUC.
  void _seguir() {
    final distrito = _elegido;
    if (!mounted || distrito == null) return;
    setState(() {
      _departamento = distrito.departamento;
      _provincia = distrito.provincia;
    });
  }

  Widget _lista(
    String clave,
    String etiqueta,
    String? valor,
    Iterable<(String, String)> opciones,
    void Function(String) elegir,
  ) => Padding(
    key: Key(clave),
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      // Con otra llave vuelve a tomar el valor que ahora corresponde.
      key: ValueKey('$clave-$valor-$_departamento-$_provincia'),
      initialValue: valor,
      isExpanded: true,
      menuMaxHeight: 360,
      decoration: InputDecoration(labelText: etiqueta),
      items: [
        for (final (codigo, nombre) in opciones)
          DropdownMenuItem(value: codigo, child: Text(nombre)),
      ],
      onChanged: opciones.isEmpty
          ? null
          : (v) {
              if (v != null) elegir(v);
            },
    ),
  );

  /// Los nombres distintos, en orden alfabético.
  List<(String, String)> _nombres(Iterable<String> nombres) => [
    for (final n in nombres.toSet().toList()..sort()) (n, n),
  ];

  @override
  Widget build(BuildContext context) {
    final todos = _todos;

    if (todos == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _error == null
            ? const Center(child: CircularProgressIndicator())
            : OutlinedButton.icon(
                onPressed: _cargar,
                icon: const Icon(Icons.refresh),
                label: Text('$_error Reintentar'),
              ),
      );
    }

    final delDepartamento = todos.where((d) => d.departamento == _departamento);
    final deLaProvincia = delDepartamento.where(
      (d) => d.provincia == _provincia,
    );
    final distritos = [for (final d in deLaProvincia) (d.codigo, d.nombre)]
      ..sort((a, b) => a.$2.compareTo(b.$2));

    return Column(
      children: [
        _lista(
          'sunat-departamento',
          'Departamento',
          _departamento,
          _nombres(todos.map((d) => d.departamento)),
          (v) => setState(() {
            _departamento = v;
            _provincia = null;
            widget.ubigeo.clear();
          }),
        ),
        _lista(
          'sunat-provincia',
          'Provincia',
          _provincia,
          _nombres(delDepartamento.map((d) => d.provincia)),
          (v) => setState(() {
            _provincia = v;
            widget.ubigeo.clear();
          }),
        ),
        _lista(
          'sunat-distrito',
          'Distrito',
          _elegido?.codigo,
          distritos,
          (v) => setState(() => widget.ubigeo.text = v),
        ),
      ],
    );
  }
}
