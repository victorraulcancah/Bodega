import 'package:flutter/material.dart';

import '../../domain/entities/producto.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../pages/producto_form_page.dart';
import 'elegir_producto.dart';

/// Qué hacer con un código que nadie tiene: crear el producto o ponérselo a uno
/// que ya existe. Devuelve a qué quedó apuntando el código, o null si se
/// canceló.
Future<Hallazgo?> registrarCodigoNuevo(
  BuildContext context, {
  required CatalogoRepository catalogo,
  required String codigo,
}) async {
  final crear = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'El código $codigo no está registrado',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.add_box_outlined),
            title: const Text('Crear producto nuevo'),
            subtitle: const Text('Con este código ya puesto'),
            onTap: () => Navigator.pop(context, true),
          ),
          ListTile(
            leading: const Icon(Icons.link),
            title: const Text('Es de un producto que ya tengo'),
            subtitle: const Text('Elige cuál y queda guardado'),
            onTap: () => Navigator.pop(context, false),
          ),
        ],
      ),
    ),
  );
  if (crear == null || !context.mounted) return null;

  if (crear) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ProductoFormPage(catalogo: catalogo, codigoInicial: codigo),
      ),
    );
  } else {
    final elegido = await elegirPresentacion(
      context,
      productos: catalogo.productos,
      titulo: '¿De qué es el código?',
      // Las fracciones (¼ kg) no tienen empaque propio que escanear.
      solo: (h) =>
          h.presentacion.codigoBarras == null && h.presentacion.factor >= 1,
    );
    if (elegido == null) return null;
    catalogo.asignarCodigo(
      elegido.producto.id,
      elegido.presentacion.id,
      codigo,
    );
  }

  // Al crear, el código pudo quedar en cualquiera de las presentaciones.
  return catalogo.buscarPorCodigo(codigo);
}
