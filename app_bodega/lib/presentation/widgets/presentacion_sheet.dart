import 'package:flutter/material.dart';

import '../../domain/entities/producto.dart';
import '../../domain/logic/medidas.dart';
import 'campo_codigo.dart';
import 'numeros.dart';

/// Hoja para agregar una presentación (saco, caja, fardo...) o cambiar la
/// [inicial]. Devuelve la [Presentacion], o null si se cierra.
Future<Presentacion?> pedirPresentacion(
  BuildContext context, {
  required UnidadBase unidad,
  required int id,
  Presentacion? inicial,
}) => showModalBottomSheet<Presentacion>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _PresentacionSheet(unidad: unidad, id: id, inicial: inicial),
);

class _PresentacionSheet extends StatefulWidget {
  final UnidadBase unidad;
  final int id;
  final Presentacion? inicial;

  const _PresentacionSheet({
    required this.unidad,
    required this.id,
    this.inicial,
  });

  @override
  State<_PresentacionSheet> createState() => _PresentacionSheetState();
}

class _PresentacionSheetState extends State<_PresentacionSheet> {
  TipoEmpaque? _tipo;
  Presentacion? get _inicial => widget.inicial;

  late final _nombre = TextEditingController(text: _inicial?.nombre);
  late final _factor = TextEditingController(
    text: _inicial == null ? '' : textoCantidad(_inicial!.factor),
  );
  late final _precio = TextEditingController(
    text: (_inicial?.precioVenta ?? 0) > 0
        ? _inicial!.precioVenta.toStringAsFixed(2)
        : '',
  );
  late final _codigo = TextEditingController(text: _inicial?.codigoBarras);
  late bool _seCompra = _inicial?.seCompra ?? true;
  late bool _seVende = _inicial?.seVende ?? true;
  String? _error;

  /// Mientras la persona no escriba un nombre propio, se arma solo.
  String _sugerido = '';

  /// Igual con el peso usual del empaque (quintal = 46 kg).
  String _pesoSugerido = '';

  void _elegir(TipoEmpaque tipo) => setState(() {
    _tipo = tipo;
    if (widget.unidad == UnidadBase.kilogramo &&
        _factor.text == _pesoSugerido) {
      final peso = tipo.pesoUsual;
      _pesoSugerido = peso == null ? '' : textoCantidad(peso);
      _factor.text = _pesoSugerido;
    }
    _sugerirNombre();
  });

  @override
  void dispose() {
    _nombre.dispose();
    _factor.dispose();
    _precio.dispose();
    _codigo.dispose();
    super.dispose();
  }

  void _sugerirNombre() {
    final factor = leerNumero(_factor.text);
    final tipo = _tipo;
    if (tipo == null) return;

    final cantidad = factor == null
        ? ''
        : widget.unidad.fraccionable
        ? ' ${textoCantidad(factor)} ${widget.unidad.simbolo}'
        : ' x ${textoCantidad(factor)}';
    final nuevo = tipo == TipoEmpaque.otro ? '' : '${tipo.nombre}$cantidad';

    if (_nombre.text == _sugerido) _nombre.text = nuevo;
    _sugerido = nuevo;
  }

  void _guardar() {
    final factor = leerNumero(_factor.text);
    final precio = leerNumero(_precio.text) ?? 0;

    final error = _nombre.text.trim().isEmpty
        ? 'Ponle un nombre a la presentación.'
        : factor == null || factor <= 0
        ? 'Indica cuánto contiene.'
        : !widget.unidad.fraccionable && factor != factor.roundToDouble()
        ? 'Debe contener un número entero de unidades.'
        : factor == 1
        ? 'Una presentación de 1 ya existe: es la unidad base.'
        : !_seCompra && !_seVende
        ? 'Marca si se compra, se vende o ambas.'
        : _seVende && precio <= 0
        ? 'Pon el precio de venta.'
        : null;

    if (error != null) {
      setState(() => _error = error);
      return;
    }

    final codigo = _codigo.text.trim();

    Navigator.pop(
      context,
      Presentacion(
        id: widget.id,
        nombre: _nombre.text.trim(),
        factor: factor!,
        // Sin elegir otro tipo se conserva su código.
        codigoSunat:
            _tipo?.codigoSunat ??
            _inicial?.codigoSunat ??
            TipoEmpaque.otro.codigoSunat,
        seCompra: _seCompra,
        seVende: _seVende,
        precioVenta: _seVende ? precio : 0,
        codigoBarras: codigo.isEmpty ? null : codigo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unidad = widget.unidad;

    return Padding(
      // Sube con el teclado.
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _inicial == null ? 'Nueva presentación' : _inicial!.nombre,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final tipo in TipoEmpaque.values)
                  if (!tipo.soloPeso || unidad == UnidadBase.kilogramo)
                    ChoiceChip(
                      label: Text(tipo.nombre),
                      selected: _tipo == tipo,
                      onSelected: (_) => _elegir(tipo),
                    ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('presentacion-factor'),
              controller: _factor,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: soloDecimal,
              decoration: InputDecoration(
                labelText:
                    '¿Cuántos ${unidad.fraccionable ? unidad.simbolo : 'unidades'} contiene?',
              ),
              onChanged: (_) => setState(_sugerirNombre),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('presentacion-nombre'),
              controller: _nombre,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Así lo compro'),
              value: _seCompra,
              onChanged: (v) => setState(() => _seCompra = v!),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Así lo vendo'),
              value: _seVende,
              onChanged: (v) => setState(() => _seVende = v!),
            ),
            if (_seVende)
              TextField(
                key: const Key('presentacion-precio'),
                controller: _precio,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: soloDecimal,
                decoration: const InputDecoration(
                  labelText: 'Precio de venta',
                  prefixText: 'S/ ',
                ),
              ),
            const SizedBox(height: 12),
            CampoCodigo(
              control: _codigo,
              etiqueta: 'Código de barras (opcional)',
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _guardar,
              child: Text(_inicial == null ? 'Agregar' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}
