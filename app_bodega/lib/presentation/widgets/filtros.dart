import 'package:flutter/material.dart';

import '../components/components.dart';
import 'hoja_formulario.dart';

/// Abre la hoja de filtros. [T] es el conjunto de filtros elegidos (un valor o
/// un registro); [campos] arma lo que se puede cambiar y [vacio] es cómo queda
/// con "Restablecer". Devuelve los filtros nuevos al aplicar, o null si se cierra.
Future<T?> pedirFiltros<T>(
  BuildContext context, {
  required T actual,
  required T vacio,
  required List<Widget> Function(T valor, ValueChanged<T> cambiar) campos,
}) => abrirFormulario<T>(
  context,
  titulo: 'Filtros',
  builder: (_) => _HojaFiltros<T>(actual: actual, vacio: vacio, campos: campos),
);

class _HojaFiltros<T> extends StatefulWidget {
  final T actual;
  final T vacio;
  final List<Widget> Function(T valor, ValueChanged<T> cambiar) campos;

  const _HojaFiltros({
    required this.actual,
    required this.vacio,
    required this.campos,
  });

  @override
  State<_HojaFiltros<T>> createState() => _HojaFiltrosState<T>();
}

class _HojaFiltrosState<T> extends State<_HojaFiltros<T>> {
  late T _valor = widget.actual;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ...widget.campos(_valor, (nuevo) => setState(() => _valor = nuevo)),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => setState(() => _valor = widget.vacio),
              icon: const Icon(Icons.restart_alt),
              label: const Text('Restablecer'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _valor),
              child: const Text('Aplicar filtros'),
            ),
          ),
        ],
      ),
    ],
  );
}

/// Un campo de la hoja de filtros, con su nombre arriba.
class FiltroSeccion extends StatelessWidget {
  final String etiqueta;
  final Widget hijo;

  const FiltroSeccion({super.key, required this.etiqueta, required this.hijo});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            etiqueta.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          hijo,
        ],
      ),
    );
  }
}

/// Elegir una de varias opciones: "Todos", "Boleta", "Factura"…
class FiltroOpciones<V> extends StatelessWidget {
  final String etiqueta;
  final V valor;

  /// Cada opción con el texto que se ve.
  final List<(V, String)> opciones;
  final ValueChanged<V> onCambio;

  const FiltroOpciones({
    super.key,
    required this.etiqueta,
    required this.valor,
    required this.opciones,
    required this.onCambio,
  });

  @override
  Widget build(BuildContext context) => FiltroSeccion(
    etiqueta: etiqueta,
    hijo: Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final (opcion, texto) in opciones)
          ChoiceChip(
            label: Text(texto),
            selected: valor == opcion,
            onSelected: (_) => onCambio(opcion),
          ),
      ],
    ),
  );
}

/// Un filtro que se prende o se apaga.
class FiltroInterruptor extends StatelessWidget {
  final String etiqueta;
  final bool valor;
  final ValueChanged<bool> onCambio;

  const FiltroInterruptor({
    super.key,
    required this.etiqueta,
    required this.valor,
    required this.onCambio,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(etiqueta),
      value: valor,
      onChanged: onCambio,
    ),
  );
}

/// El botón de filtros: abre la hoja y muestra cuántos hay puestos.
class BotonFiltros extends StatelessWidget {
  final int activos;
  final VoidCallback onPressed;

  const BotonFiltros({
    super.key,
    required this.activos,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: activos > 0,
    label: Text('$activos'),
    child: IconButton.filledTonal(
      tooltip: 'Filtros',
      style: IconButton.styleFrom(fixedSize: const Size(48, 48)),
      onPressed: onPressed,
      icon: const Icon(Icons.filter_alt_outlined),
    ),
  );
}

/// La búsqueda de una lista, con el botón de filtros al lado.
class BarraBusqueda extends StatelessWidget {
  final String hint;
  final ValueChanged<String>? onChanged;
  final TextEditingController? controller;
  final Key? campoKey;

  /// Cuántos filtros hay puestos.
  final int filtros;

  /// null: esta lista no tiene filtros.
  final VoidCallback? onFiltros;

  const BarraBusqueda({
    super.key,
    required this.hint,
    this.onChanged,
    this.controller,
    this.campoKey,
    this.filtros = 0,
    this.onFiltros,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextField(
          key: campoKey,
          controller: controller,
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: const Icon(Icons.search),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
      if (onFiltros != null) ...[
        const SizedBox(width: 8),
        BotonFiltros(activos: filtros, onPressed: onFiltros!),
      ],
    ],
  );
}

/// Para pantallas sin búsqueda: lo que se está viendo y el botón de filtros.
class BarraFiltros extends StatelessWidget {
  final String descripcion;
  final int filtros;
  final VoidCallback onFiltros;

  const BarraFiltros({
    super.key,
    required this.descripcion,
    required this.filtros,
    required this.onFiltros,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(descripcion, style: Theme.of(context).textTheme.titleSmall),
      ),
      BotonFiltros(activos: filtros, onPressed: onFiltros),
    ],
  );
}

/// Las tarjetas informativas de una pantalla, de a dos por fila, dentro de una
/// hoja que se abre desde "Acciones".
Future<void> abrirResumen(
  BuildContext context, {
  required String titulo,
  required WidgetBuilder tarjetas,
}) => abrirFormulario<void>(context, titulo: titulo, builder: tarjetas);

/// Reparte [tarjetas] en dos columnas.
class TarjetasInfo extends StatelessWidget {
  final List<Widget> tarjetas;

  const TarjetasInfo({super.key, required this.tarjetas});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, restricciones) {
      final ancho = (restricciones.maxWidth - 12) / 2;

      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final tarjeta in tarjetas)
            SizedBox(width: ancho, child: tarjeta),
        ],
      );
    },
  );
}

/// Una tarjeta informativa de la hoja de resumen.
class TarjetaInfo extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final String valor;
  final Color color;

  const TarjetaInfo({
    super.key,
    required this.icono,
    required this.etiqueta,
    required this.valor,
    required this.color,
  });

  @override
  Widget build(BuildContext context) =>
      AppStatCard(icon: icono, label: etiqueta, value: valor, color: color);
}
