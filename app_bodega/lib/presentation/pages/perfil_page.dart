import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/sesion.dart';
import '../widgets/salida.dart';
import '../widgets/selector_apariencia.dart';
import '../widgets/tarjeta_plan.dart';
import '../../domain/repositories/sesion_repository.dart';
import '../components/components.dart';
import '../modules/app_modulo.dart';
import '../widgets/aviso.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/campo_clave.dart';
import '../widgets/hoja_formulario.dart';

/// La propia cuenta: quién soy, mi bodega, mi contraseña y la salida.
class PerfilPage extends StatelessWidget {
  final AppModulo modulo;
  final Usuario usuario;
  final SesionRepository sesion;

  const PerfilPage({
    super.key,
    required this.modulo,
    required this.usuario,
    required this.sesion,
  });

  Future<void> _cambiarNombre(BuildContext context) async {
    final listo = await abrirFormulario<bool>(
      context,
      titulo: 'Cambiar nombre',
      builder: (_) => _FormularioNombre(sesion: sesion, actual: usuario.nombre),
    );
    if (listo == true && context.mounted) {
      avisar(context, 'Nombre actualizado.');
    }
  }

  Future<void> _cambiarClave(BuildContext context) async {
    final listo = await abrirFormulario<bool>(
      context,
      titulo: 'Cambiar contraseña',
      builder: (_) => _FormularioClave(sesion: sesion),
    );
    if (listo == true && context.mounted) {
      avisar(context, 'Contraseña cambiada.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final vence = usuario.venceEl;
    final dias = usuario.diasPorVencer;

    Widget dato(IconData icono, String etiqueta, String valor) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icono),
      title: Text(valor),
      subtitle: Text(etiqueta),
    );

    return Column(
      children: [
        AppPageHeader(icon: modulo.iconoActivo, title: modulo.titulo),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    dato(Icons.person_outline, 'Nombre', usuario.nombre),
                    dato(Icons.mail_outline, 'Correo', usuario.email),
                    dato(Icons.badge_outlined, 'Rol', usuario.rolNombre),
                    dato(Icons.storefront_outlined, 'Bodega', usuario.bodega),
                    if (vence != null)
                      dato(
                        Icons.event_outlined,
                        'La app está pagada hasta',
                        DateFormat('dd/MM/yyyy').format(vence),
                      ),
                    if (dias != null)
                      Text(
                        dias == 0
                            ? 'El servicio vence hoy.'
                            : 'El servicio vence en $dias días.',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _cambiarNombre(context),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Cambiar nombre'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _cambiarClave(context),
                icon: const Icon(Icons.lock_reset),
                label: const Text('Cambiar contraseña'),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => confirmarSalida(context, sesion),
                icon: const Icon(Icons.logout),
                label: const Text('Cerrar sesión'),
              ),
              const SizedBox(height: 16),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Apariencia', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    const SelectorMenu(),
                    const SizedBox(height: 8),
                    const SelectorTema(),
                  ],
                ),
              ),
              TarjetaPlan(sesion: sesion),
            ],
          ),
        ),
      ],
    );
  }
}

class _FormularioNombre extends StatefulWidget {
  final SesionRepository sesion;
  final String actual;

  const _FormularioNombre({required this.sesion, required this.actual});

  @override
  State<_FormularioNombre> createState() => _FormularioNombreState();
}

class _FormularioNombreState extends State<_FormularioNombre> {
  late final _nombre = TextEditingController(text: widget.actual);

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const Key('perfil-nombre'),
        controller: _nombre,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Nombre'),
      ),
      const SizedBox(height: 16),
      BotonEnviar(
        texto: 'Guardar',
        enviar: () async {
          await widget.sesion.actualizarPerfil(_nombre.text.trim());
          if (context.mounted) Navigator.pop(context, true);
        },
      ),
    ],
  );
}

class _FormularioClave extends StatefulWidget {
  final SesionRepository sesion;

  const _FormularioClave({required this.sesion});

  @override
  State<_FormularioClave> createState() => _FormularioClaveState();
}

class _FormularioClaveState extends State<_FormularioClave> {
  final _actual = TextEditingController();
  final _nueva = TextEditingController();

  @override
  void dispose() {
    _actual.dispose();
    _nueva.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CampoClave(
        key: const Key('perfil-actual'),
        control: _actual,
        etiqueta: 'Contraseña actual',
      ),
      const SizedBox(height: 12),
      CampoClave(
        key: const Key('perfil-nueva'),
        control: _nueva,
        etiqueta: 'Contraseña nueva (mínimo 8)',
      ),
      const SizedBox(height: 16),
      BotonEnviar(
        texto: 'Cambiar',
        enviar: () async {
          await widget.sesion.cambiarClave(_actual.text, _nueva.text);
          if (context.mounted) Navigator.pop(context, true);
        },
      ),
    ],
  );
}
