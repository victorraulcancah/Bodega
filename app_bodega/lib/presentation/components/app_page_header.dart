import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';

/// Quién ingresó y el menú: los encabezados de los módulos los muestran.
class PerfilScope extends InheritedWidget {
  final String nombre;
  final String rol;
  final VoidCallback onPerfil;
  final VoidCallback onSalir;

  /// null: el menú ya está a la vista.
  final VoidCallback? onMenu;

  /// Abre el centro de ayuda; null: no hay guías para quien ingresó.
  final VoidCallback? onAyuda;

  const PerfilScope({
    super.key,
    required this.nombre,
    required this.rol,
    required this.onPerfil,
    required this.onSalir,
    this.onMenu,
    this.onAyuda,
    required super.child,
  });

  static PerfilScope? de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PerfilScope>();

  @override
  bool updateShouldNotify(PerfilScope anterior) =>
      nombre != anterior.nombre ||
      rol != anterior.rol ||
      (onMenu == null) != (anterior.onMenu == null) ||
      (onAyuda == null) != (anterior.onAyuda == null);
}

/// El nombre de pila y las iniciales de quien ingresó.
class _Perfil extends StatelessWidget {
  final PerfilScope perfil;

  const _Perfil(this.perfil);

  @override
  Widget build(BuildContext context) {
    final partes = perfil.nombre
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final iniciales = partes.take(2).map((p) => p[0].toUpperCase()).join();

    return PopupMenuButton<VoidCallback>(
      tooltip: perfil.rol.isEmpty
          ? perfil.nombre
          : '${perfil.nombre} · ${perfil.rol}',
      position: PopupMenuPosition.under,
      onSelected: (accion) => accion(),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: perfil.onPerfil,
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.account_circle_outlined),
            title: Text('Ver perfil'),
          ),
        ),
        PopupMenuItem(
          value: perfil.onSalir,
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout),
            title: Text('Cerrar sesión'),
          ),
        ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 80),
            child: Text(
              partes.firstOrNull ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 6),
          CircleAvatar(
            radius: 17,
            backgroundColor: Colors.white,
            child: Text(
              iniciales,
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                color: AppTheme.brandDark,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Encabezado de una vista y lo más alto de la pantalla: franja verde delgada
/// con las esquinas inferiores redondeadas, ícono, título, subtítulo y, a la
/// derecha, un widget opcional ([trailing]). Se extiende bajo la barra de
/// estado.
class AppPageHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const AppPageHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final perfil = PerfilScope.de(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Hora y batería en blanco sobre el verde.
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.paddingOf(context).top + 4,
          12,
          8,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTheme.primary, AppTheme.brandDarkAlt],
          ),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
        ),
        child: Row(
          children: [
            if (perfil?.onMenu case final abrir?)
              IconButton(
                tooltip: 'Abrir menú',
                color: Colors.white,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.18),
                ),
                onPressed: abrir,
                icon: const Icon(Icons.menu),
              )
            else
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: Colors.white, size: 19),
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      height: 1.2,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.85),
                        height: 1.2,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (perfil?.onAyuda case final ayuda?)
              IconButton(
                tooltip: 'Ayuda',
                color: Colors.white,
                visualDensity: VisualDensity.compact,
                onPressed: ayuda,
                icon: const Icon(Icons.help_outline),
              ),
            if (perfil != null) ...[const SizedBox(width: 4), _Perfil(perfil)],
          ],
        ),
      ),
    );
  }
}
