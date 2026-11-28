import 'package:flutter/material.dart';

import '../../domain/entities/acceso.dart';
import '../../domain/repositories/acceso_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../modules/boton_acciones.dart';
import '../widgets/datos_remotos.dart';
import 'rol_form_page.dart';

/// Los roles de la bodega: qué pantallas ve y qué puede hacer cada uno.
class RolesPage extends StatefulWidget {
  final AppModulo modulo;
  final AccesoRepository acceso;

  const RolesPage({super.key, required this.modulo, required this.acceso});

  @override
  State<RolesPage> createState() => _RolesPageState();
}

class _RolesPageState extends State<RolesPage> {
  final _lista = GlobalKey<DatosRemotosState<List<Rol>>>();

  Future<void> _abrir([Rol? rol]) async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RolFormPage(acceso: widget.acceso, rol: rol),
      ),
    );
    if (cambio == true) await _lista.currentState?.recargar();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            AppPageHeader(
              icon: widget.modulo.iconoActivo,
              title: widget.modulo.titulo,
              subtitle: 'Qué ve y qué puede hacer cada quien',
            ),
            Expanded(
              child: DatosRemotos<List<Rol>>(
                key: _lista,
                cargar: widget.acceso.roles,
                builder: (context, roles, recargar) => RefreshIndicator(
                  onRefresh: recargar,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
                    children: [
                      if (roles.isEmpty)
                        const AppEmptyState(
                          icon: Icons.admin_panel_settings_outlined,
                          title: 'Todavía no hay roles',
                          message:
                              'Crea uno, por ejemplo "Cajero", y luego '
                              'asígnalo a un usuario.',
                        ),
                      for (final rol in roles)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            onTap: () => _abrir(rol),
                            padding: EdgeInsets.zero,
                            child: ListTile(
                              leading: const Icon(Icons.badge_outlined),
                              title: Text(rol.nombre),
                              subtitle: Text(
                                '${rol.usuarios} '
                                '${rol.usuarios == 1 ? 'usuario' : 'usuarios'}'
                                ' · ${rol.permisos.length} permisos',
                              ),
                              trailing: const Icon(Icons.chevron_right),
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
          construidas: {'Nuevo rol': _abrir},
        ),
      ],
    );
  }
}
