import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/acceso.dart';
import '../../domain/repositories/acceso_repository.dart';
import '../components/components.dart';
import '../widgets/aviso.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/datos_remotos.dart';

/// Crear o cambiar un rol marcando pantallas y acciones. Devuelve true si algo
/// cambió.
class RolFormPage extends StatefulWidget {
  final AccesoRepository acceso;

  /// null para crear uno nuevo.
  final Rol? rol;

  const RolFormPage({super.key, required this.acceso, this.rol});

  @override
  State<RolFormPage> createState() => _RolFormPageState();
}

class _RolFormPageState extends State<RolFormPage> {
  late final _nombre = TextEditingController(text: widget.rol?.nombre);
  late final Set<String> _permisos = {...?widget.rol?.permisos};

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  /// Para hacer algo en un módulo hay que poder verlo.
  void _marcar(ModuloPermisos modulo, String clave, bool activo) {
    final ver = '${modulo.modulo}.ver';

    setState(() {
      if (activo) {
        _permisos.addAll([
          clave,
          if (modulo.acciones.any((a) => a.clave == ver)) ver,
        ]);
      } else if (clave == ver) {
        _permisos.removeAll(modulo.acciones.map((a) => a.clave));
      } else {
        _permisos.remove(clave);
      }
    });
  }

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) throw const ApiException('Ponle un nombre al rol.');
    if (_permisos.isEmpty) {
      throw const ApiException('Marca al menos un permiso.');
    }

    await widget.acceso.guardarRol(
      id: widget.rol?.id,
      nombre: nombre,
      permisos: _permisos,
    );
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _borrar() async {
    try {
      await widget.acceso.eliminarRol(widget.rol!.id);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rol = widget.rol;

    return Scaffold(
      body: Column(
        children: [
          AppPageHeader(
            icon: Icons.admin_panel_settings,
            title: rol == null ? 'Nuevo rol' : rol.nombre,
            trailing: IconButton(
              tooltip: 'Cerrar',
              color: Colors.white,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: DatosRemotos<List<ModuloPermisos>>(
              enVivo: false,
              cargar: widget.acceso.permisos,
              builder: (context, modulos, _) => SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const Key('rol-nombre'),
                      controller: _nombre,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del rol',
                      ),
                    ),
                    for (final modulo in modulos) ...[
                      const SizedBox(height: 12),
                      AppCard(
                        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              modulo.nombre,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            for (final accion in modulo.acciones)
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(accion.nombre),
                                value: _permisos.contains(accion.clave),
                                onChanged: (v) =>
                                    _marcar(modulo, accion.clave, v),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    BotonEnviar(texto: 'Guardar rol', enviar: _guardar),
                    if (rol != null && rol.usuarios == 0)
                      TextButton.icon(
                        onPressed: _borrar,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Borrar rol'),
                      ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
