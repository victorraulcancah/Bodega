import 'package:flutter/material.dart';

import '../../domain/entities/sesion.dart';
import '../../theme/app_theme.dart';
import '../modules/app_modulo.dart';
import 'selector_apariencia.dart';

/// El menú de la izquierda: la bodega, los módulos que permite el rol y cómo se
/// quiere ver la app.
class MenuLateral extends StatelessWidget {
  final Usuario usuario;
  final List<AppModulo> modulos;
  final AppModulo actual;
  final ValueChanged<AppModulo> onSelect;

  const MenuLateral({
    super.key,
    required this.usuario,
    required this.modulos,
    required this.actual,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: scheme.surfaceContainerLowest,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.paddingOf(context).top + 14,
              16,
              14,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppTheme.primary, AppTheme.brandDarkAlt],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  usuario.bodega,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  [
                    usuario.nombre,
                    usuario.rolNombre,
                  ].where((t) => t.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
              children: [
                for (final m in modulos)
                  ListTile(
                    dense: true,
                    selected: m.slug == actual.slug,
                    selectedTileColor: scheme.primary.withValues(alpha: 0.12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: Icon(
                      m.slug == actual.slug ? m.iconoActivo : m.icono,
                    ),
                    title: Text(
                      m.titulo,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: () => onSelect(m),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          const SafeArea(
            top: false,
            right: false,
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Column(
                children: [SelectorMenu(), SizedBox(height: 8), SelectorTema()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
