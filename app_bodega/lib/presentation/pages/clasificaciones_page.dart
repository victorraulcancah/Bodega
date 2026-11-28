import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/producto.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../components/components.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/dialogos.dart';
import '../widgets/hoja_formulario.dart';

/// Renombrar y borrar categorías, marcas y sus hijas. Se crean al registrar un
/// producto.
class ClasificacionesPage extends StatelessWidget {
  final CatalogoRepository catalogo;

  const ClasificacionesPage({super.key, required this.catalogo});

  Future<void> _editar(BuildContext context, Clasificacion c) =>
      abrirFormulario<void>(
        context,
        titulo: c.nombre,
        builder: (_) => _Formulario(catalogo: catalogo, clasificacion: c),
      );

  Widget _seccion(
    BuildContext context,
    String titulo,
    List<Clasificacion> lista,
  ) {
    Widget fila(Clasificacion c, {bool hija = false}) => ListTile(
      contentPadding: EdgeInsets.only(left: hija ? 24 : 0),
      dense: hija,
      title: Text(c.nombre),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () => _editar(context, c),
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titulo,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (lista.isEmpty) const Text('Todavía no hay ninguna.'),
          for (final c in lista) ...[
            fila(c),
            for (final h in c.hijas) fila(h, hija: true),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        AppPageHeader(
          icon: Icons.account_tree_outlined,
          title: 'Categorías y marcas',
          trailing: IconButton(
            tooltip: 'Cerrar',
            color: Colors.white,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: catalogo,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _seccion(context, 'Categorías', catalogo.categorias),
                const SizedBox(height: 12),
                _seccion(context, 'Marcas', catalogo.marcas),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _Formulario extends StatefulWidget {
  final CatalogoRepository catalogo;
  final Clasificacion clasificacion;

  const _Formulario({required this.catalogo, required this.clasificacion});

  @override
  State<_Formulario> createState() => _FormularioState();
}

class _FormularioState extends State<_Formulario> {
  late final _nombre = TextEditingController(text: widget.clasificacion.nombre);
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) throw const ApiException('Escribe el nombre.');

    await widget.catalogo.renombrarClasificacion(
      widget.clasificacion.id,
      nombre,
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _eliminar() async {
    final seguro = await confirmar(
      context,
      titulo: '¿Eliminar ${widget.clasificacion.nombre}?',
      mensaje: widget.clasificacion.hijas.isEmpty
          ? 'Solo se puede si ningún producto la usa.'
          : 'Se borran también las que dependen de ella.',
    );
    if (!seguro) return;

    try {
      await widget.catalogo.eliminarClasificacion(widget.clasificacion.id);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const Key('clasificacion-nombre'),
        controller: _nombre,
        decoration: const InputDecoration(labelText: 'Nombre'),
      ),
      const SizedBox(height: 16),
      BotonEnviar(texto: 'Guardar', enviar: _guardar),
      TextButton.icon(
        onPressed: _eliminar,
        icon: const Icon(Icons.delete_outline),
        label: const Text('Eliminar'),
      ),
      if (_error != null)
        Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );
}
