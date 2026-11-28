import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/producto.dart';
import '../../domain/repositories/catalogo_repository.dart';
import '../pages/producto_form_page.dart';
import 'aviso.dart';
import 'elegir_producto.dart';

/// Lee un código y dice a qué apunta. Si nadie lo tiene y el rol lo permite,
/// ofrece crear el producto o ponérselo a uno que ya existe. Devuelve null si no
/// se resolvió.
Future<Hallazgo?> resolverCodigo(
  BuildContext context, {
  required CatalogoRepository catalogo,
  required String codigo,
  required bool puedeCrear,
}) async {
  try {
    final conocido = await catalogo.buscarPorCodigo(codigo);
    if (conocido != null || !context.mounted) return conocido;

    if (!puedeCrear) {
      avisar(
        context,
        'El código $codigo no está registrado. Pide que lo agreguen.',
      );
      return null;
    }
    return await _registrar(context, catalogo, codigo);
  } on ApiException catch (e) {
    if (context.mounted) avisar(context, e.mensaje);
    return null;
  }
}

Future<Hallazgo?> _registrar(
  BuildContext context,
  CatalogoRepository catalogo,
  String codigo,
) async {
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
    await catalogo.asignarCodigo(elegido.presentacion.id, codigo);
  }

  // Al crear, el código pudo quedar en cualquiera de las presentaciones.
  return catalogo.buscarPorCodigo(codigo);
}
