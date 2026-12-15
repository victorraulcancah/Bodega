import 'package:flutter/material.dart';

import '../../domain/repositories/sesion_repository.dart';
import 'dialogos.dart';

/// Cierra la sesión, si la persona lo confirma.
Future<void> confirmarSalida(
  BuildContext context,
  SesionRepository sesion,
) async {
  final seguro = await confirmar(
    context,
    titulo: '¿Cerrar sesión?',
    mensaje: 'Para volver a entrar necesitarás tu contraseña.',
    accion: 'Salir',
  );
  if (seguro) await sesion.salir();
}
