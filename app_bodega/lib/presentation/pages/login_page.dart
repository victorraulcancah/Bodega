import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../core/network/api_exception.dart';
import '../../domain/repositories/sesion_repository.dart';
import '../widgets/boton_enviar.dart';
import '../widgets/boton_huella.dart';
import '../widgets/campo_clave.dart';

/// La entrada a la app. Las cuentas las crea el administrador (las del dueño) y
/// el dueño (las de sus usuarios).
class LoginPage extends StatefulWidget {
  final SesionRepository sesion;

  const LoginPage({super.key, required this.sesion});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _clave = TextEditingController();
  late final _servidor = TextEditingController(text: widget.sesion.servidor);
  bool _verServidor = false;
  bool _recordar = false;
  bool _conHuella = false;
  String? _errorHuella;

  @override
  void initState() {
    super.initState();
    _cargarRecuerdo();
  }

  /// Lo que dejó guardado la última vez: el correo y si hay huella para entrar.
  Future<void> _cargarRecuerdo() async {
    final correo = await widget.sesion.correoRecordado();
    final huella = await widget.sesion.puedeEntrarConHuella();
    if (!mounted) return;
    setState(() {
      if (correo != null && _email.text.isEmpty) {
        _email.text = correo;
        _recordar = true;
      }
      _conHuella = huella;
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _clave.dispose();
    _servidor.dispose();
    super.dispose();
  }

  Future<void> _ingresar() async {
    await widget.sesion.cambiarServidor(_servidor.text);
    await widget.sesion.ingresar(_email.text, _clave.text, recordar: _recordar);
  }

  Future<void> _conLaHuella() async {
    await widget.sesion.cambiarServidor(_servidor.text);
    try {
      await widget.sesion.ingresarConHuella();
    } on ApiException catch (e) {
      // Si la clave cambió, ya no hay huella que valga.
      await _cargarRecuerdo();
      if (mounted) setState(() => _errorHuella = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aviso = widget.sesion.aviso;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Image.asset(
                          'assets/logo/icono.png',
                          width: 88,
                          height: 88,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      AppConstants.appName,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'El sistema de tu bodega',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    if (aviso != null) ...[
                      Text(
                        aviso,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      key: const Key('login-email'),
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.username],
                      decoration: const InputDecoration(
                        labelText: 'Correo',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                    ),
                    const SizedBox(height: 12),
                    CampoClave(
                      key: const Key('login-clave'),
                      control: _clave,
                      autofill: const [AutofillHints.password],
                    ),
                    CheckboxListTile(
                      key: const Key('login-recordar'),
                      value: _recordar,
                      onChanged: (v) => setState(() => _recordar = v ?? false),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Recordarme'),
                      subtitle: const Text(
                        'Guarda tu correo y tu clave en este teléfono.',
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_verServidor) ...[
                      TextField(
                        key: const Key('login-servidor'),
                        controller: _servidor,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Dirección del servidor',
                          prefixIcon: Icon(Icons.dns_outlined),
                          helperText: 'Ejemplo: 192.168.1.10:8000',
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    BotonEnviar(texto: 'Ingresar', enviar: _ingresar),
                    if (_errorHuella != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _errorHuella!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    if (_conHuella) ...[
                      const SizedBox(height: 8),
                      BotonHuella(enviar: _conLaHuella),
                    ],
                    TextButton(
                      onPressed: () =>
                          setState(() => _verServidor = !_verServidor),
                      child: Text(
                        _verServidor ? 'Ocultar servidor' : 'Cambiar servidor',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      key: const Key('login-brintech'),
                      onPressed: () => launchUrl(
                        Uri.parse('https://brintech.tech/'),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: const Text('Desarrollado por Brintech'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
