import 'package:flutter/material.dart';

import '../../data/repositorios.dart';
import '../../domain/repositories/sesion_repository.dart';
import '../components/components.dart';
import 'login_page.dart';
import 'main_shell_page.dart';

/// Decide qué se ve según la sesión: la entrada o la app.
class AccesoPage extends StatefulWidget {
  final SesionRepository sesion;

  /// Se crean de cero en cada ingreso.
  final Repositorios Function() crearRepositorios;

  const AccesoPage({
    super.key,
    required this.sesion,
    required this.crearRepositorios,
  });

  @override
  State<AccesoPage> createState() => _AccesoPageState();
}

class _AccesoPageState extends State<AccesoPage> {
  Repositorios? _repositorios;
  int? _de;

  @override
  void dispose() {
    _repositorios?.cerrar();
    super.dispose();
  }

  /// Los datos de un usuario no pasan al siguiente.
  Repositorios _para(int usuario) {
    if (_de != usuario) {
      _soltar();
      _de = usuario;
      _repositorios = widget.crearRepositorios();
    }
    return _repositorios!;
  }

  void _soltar() {
    final anteriores = _repositorios;
    _repositorios = null;
    _de = null;
    // Cuando las pantallas que los usaban ya no están.
    if (anteriores != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        anteriores.olvidar();
        anteriores.cerrar();
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.sesion,
    builder: (context, _) {
      final sesion = widget.sesion;
      final usuario = sesion.usuario;

      if (sesion.restaurando) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (usuario != null) {
        return MainShellPage(
          key: ValueKey(usuario.id),
          usuario: usuario,
          sesion: sesion,
          repositorios: _para(usuario.id),
        );
      }
      _soltar();

      if (sesion.sinConexion) {
        return Scaffold(
          body: AppEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'Sin conexión',
            message: sesion.aviso,
            action: Column(
              children: [
                FilledButton.icon(
                  onPressed: sesion.restaurar,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
                TextButton(
                  onPressed: sesion.salir,
                  child: const Text('Ingresar con otra cuenta'),
                ),
              ],
            ),
          ),
        );
      }
      return LoginPage(sesion: sesion);
    },
  );
}
