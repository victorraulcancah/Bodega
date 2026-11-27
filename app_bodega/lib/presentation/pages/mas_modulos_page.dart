import 'package:flutter/material.dart';

import '../components/components.dart';
import '../modules/app_modulo.dart';

/// Los módulos que no caben en la barra inferior, en forma de botones.
class MasModulosPage extends StatelessWidget {
  final List<AppModulo> modulos;
  final AppModulo? actual;
  final ValueChanged<AppModulo> onSelect;

  const MasModulosPage({
    super.key,
    required this.modulos,
    required this.actual,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        const AppPageHeader(icon: Icons.apps_outlined, title: 'Más'),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.15,
            ),
            itemCount: modulos.length,
            itemBuilder: (context, i) {
              final m = modulos[i];
              final activo = m.slug == actual?.slug;
              return AppEntrance(
                delay: Duration(milliseconds: 40 * i),
                offset: 12,
                child: AppPressScale(
                  scale: 0.96,
                  child: Material(
                    color: activo
                        ? scheme.primary.withValues(alpha: 0.08)
                        : scheme.surfaceContainerLowest,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: activo ? scheme.primary : scheme.outlineVariant,
                      ),
                    ),
                    child: InkWell(
                      onTap: () => onSelect(m),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: scheme.primary.withValues(
                                  alpha: activo ? 0.18 : 0.10,
                                ),
                              ),
                              child: Icon(
                                activo ? m.iconoActivo : m.icono,
                                size: 26,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            // Dos líneas: "Cuentas por cobrar" no cabe en una.
                            Flexible(
                              child: Text(
                                m.titulo,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
