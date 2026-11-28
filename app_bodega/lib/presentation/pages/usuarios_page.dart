import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../domain/entities/acceso.dart';
import '../../domain/repositories/acceso_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/aviso.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/campo_clave.dart';
import '../widgets/datos_remotos.dart';
import '../widgets/hoja_formulario.dart';

typedef _Datos = ({List<Empleado> usuarios, List<Rol> roles});

/// Las personas que trabajan en la bodega y el rol de cada una.
class UsuariosPage extends StatefulWidget {
  final AppModulo modulo;
  final AccesoRepository acceso;

  const UsuariosPage({super.key, required this.modulo, required this.acceso});

  @override
  State<UsuariosPage> createState() => _UsuariosPageState();
}

class _UsuariosPageState extends State<UsuariosPage> {
  final _lista = GlobalKey<DatosRemotosState<_Datos>>();

  Future<_Datos> _cargar() async => (
    usuarios: await widget.acceso.usuarios(),
    roles: await widget.acceso.roles(),
  );

  Future<void> _abrir(List<Rol> roles, [Empleado? empleado]) async {
    if (roles.isEmpty) {
      avisar(context, 'Primero crea un rol en "Roles y accesos".');
      return;
    }

    final listo = await abrirFormulario<bool>(
      context,
      titulo: empleado == null ? 'Nuevo usuario' : empleado.nombre,
      builder: (_) => _FormularioUsuario(
        acceso: widget.acceso,
        roles: roles,
        empleado: empleado,
      ),
    );
    if (listo == true) await _lista.currentState?.recargar();
  }

  /// El botón "Acciones" usa los roles que ya se cargaron.
  Future<void> _nuevo() async {
    try {
      final roles = await widget.acceso.roles();
      if (mounted) await _abrir(roles);
    } on ApiException catch (e) {
      if (mounted) avisar(context, e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: widget.modulo.iconoActivo,
              title: widget.modulo.titulo,
            ),
            Expanded(
              child: DatosRemotos<_Datos>(
                key: _lista,
                cargar: _cargar,
                builder: (context, datos, recargar) => RefreshIndicator(
                  onRefresh: recargar,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                    children: [
                      for (final u in datos.usuarios)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            // La cuenta del dueño se cambia en su Perfil.
                            onTap: u.esDueno
                                ? null
                                : () => _abrir(datos.roles, u),
                            padding: EdgeInsets.zero,
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: scheme.primaryContainer,
                                child: Text(
                                  u.nombre.isEmpty
                                      ? '?'
                                      : u.nombre[0].toUpperCase(),
                                ),
                              ),
                              title: Text(u.nombre),
                              subtitle: Text('${u.rolNombre} · ${u.email}'),
                              trailing: !u.activo
                                  ? Text(
                                      'Inactivo',
                                      style: TextStyle(color: scheme.error),
                                    )
                                  : u.esDueno
                                  ? null
                                  : const Icon(Icons.chevron_right),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        BotonAcciones(
          modulo: widget.modulo,
          construidas: {'Nuevo usuario': _nuevo},
        ),
      ],
    );
  }
}

class _FormularioUsuario extends StatefulWidget {
  final AccesoRepository acceso;
  final List<Rol> roles;

  /// null para crear uno nuevo.
  final Empleado? empleado;

  const _FormularioUsuario({
    required this.acceso,
    required this.roles,
    this.empleado,
  });

  @override
  State<_FormularioUsuario> createState() => _FormularioUsuarioState();
}

class _FormularioUsuarioState extends State<_FormularioUsuario> {
  late final _nombre = TextEditingController(text: widget.empleado?.nombre);
  final _email = TextEditingController();
  final _clave = TextEditingController();
  late int? _rol = widget.empleado?.rolId;
  late bool _activo = widget.empleado?.activo ?? true;

  bool get _esNuevo => widget.empleado == null;

  @override
  void dispose() {
    _nombre.dispose();
    _email.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    final rol = _rol;
    if (nombre.isEmpty) throw const ApiException('Escribe el nombre.');
    if (rol == null) throw const ApiException('Elige un rol.');

    if (_esNuevo) {
      await widget.acceso.crearUsuario(
        nombre: nombre,
        email: _email.text.trim(),
        password: _clave.text,
        rolId: rol,
      );
    } else {
      await widget.acceso.actualizarUsuario(
        widget.empleado!.id,
        nombre: nombre,
        rolId: rol,
        activo: _activo,
        password: _clave.text.isEmpty ? null : _clave.text,
      );
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const Key('usuario-nombre'),
        controller: _nombre,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Nombre'),
      ),
      const SizedBox(height: 12),
      if (_esNuevo) ...[
        TextField(
          key: const Key('usuario-email'),
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Correo (para ingresar)',
          ),
        ),
        const SizedBox(height: 12),
      ],
      DropdownButtonFormField<int>(
        key: const Key('usuario-rol'),
        initialValue: _rol,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Rol'),
        items: [
          for (final r in widget.roles)
            DropdownMenuItem(value: r.id, child: Text(r.nombre)),
        ],
        onChanged: (v) => _rol = v,
      ),
      const SizedBox(height: 12),
      CampoClave(
        key: const Key('usuario-clave'),
        control: _clave,
        etiqueta: _esNuevo
            ? 'Contraseña (mínimo 8)'
            : 'Nueva contraseña (opcional)',
      ),
      if (!_esNuevo)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Puede ingresar'),
          value: _activo,
          onChanged: (v) => setState(() => _activo = v),
        ),
      const SizedBox(height: 16),
      BotonEnviar(
        texto: _esNuevo ? 'Crear usuario' : 'Guardar cambios',
        enviar: _guardar,
      ),
    ],
  );
}
