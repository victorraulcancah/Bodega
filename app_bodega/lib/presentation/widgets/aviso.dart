import 'package:flutter/material.dart';

/// Un mensaje corto abajo, sin tapar el botón "Acciones".
void avisar(BuildContext context, String mensaje) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(mensaje),
        margin: const EdgeInsets.fromLTRB(16, 0, 96, 16),
      ),
    );
}
