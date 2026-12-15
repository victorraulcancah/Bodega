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
            // Tres columnas en el celular: los módulos entran sin deslizar.
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 130,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.86,
            ),
            itemCount: modulos.length,
            itemBuilder: (context, i) {
              final m = modulos[i];
              final activo = m.slug == actual?.slug;
              return AppEntrance(
                delay: Duration(milliseconds: 35 * i),
                offset: 12,
                child: AppPressScale(
                  scale: 0.96,
                  child: AppCard(
                    onTap: () => onSelect(m),
                    seleccionada: activo,
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: activo
                                ? scheme.primary
                                : scheme.primary.withValues(alpha: 0.12),
                          ),
                          child: Icon(
                            activo ? m.iconoActivo : m.icono,
                            size: 25,
                            color: activo ? scheme.onPrimary : scheme.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Dos líneas: "Cuentas por cobrar" no cabe en una.
                        Flexible(
                          child: Text(
                            m.titulo,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ],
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
