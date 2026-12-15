import 'package:flutter/material.dart';

import 'core/constants/app_constants.dart';
import 'core/network/api_client.dart';
import 'core/storage/almacen.dart';
import 'data/api/consulta_api.dart';
import 'data/api/sesion_api.dart';
import 'data/repositorios.dart';
import 'domain/repositories/consulta_repository.dart';
import 'domain/repositories/sesion_repository.dart';
import 'presentation/pages/acceso_page.dart';
import 'presentation/state/control_tema.dart';
import 'presentation/widgets/campo_documento.dart';
import 'presentation/widgets/selector_tema.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final almacen = AlmacenSeguro();
  final api = ApiClient(almacen: almacen);
  runApp(
    MyApp(
      tema: ControlTema(almacen)..restaurar(),
      sesion: SesionApi(api),
      crearRepositorios: () => Repositorios.api(api),
      consulta: ConsultaApi(api),
    ),
  );
}

class MyApp extends StatefulWidget {
  final SesionRepository sesion;
  final Repositorios Function() crearRepositorios;

  /// Autocompletar por DNI o RUC; null: se escribe a mano.
  final ConsultaRepository? consulta;

  /// Claro, oscuro o el del teléfono; null: empieza con el del teléfono.
  final ControlTema? tema;

  const MyApp({
    super.key,
    this.tema,
    required this.sesion,
    required this.crearRepositorios,
    this.consulta,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navegador = GlobalKey<NavigatorState>();
  late final _tema = widget.tema ?? ControlTema();

  @override
  void initState() {
    super.initState();
    widget.sesion.addListener(_alCambiarSesion);
    widget.sesion.restaurar();
  }

  @override
  void dispose() {
    widget.sesion.removeListener(_alCambiarSesion);
    super.dispose();
  }

  /// Sin sesión no queda ninguna pantalla abierta encima de la entrada.
  void _alCambiarSesion() {
    if (widget.sesion.usuario == null) {
      _navegador.currentState?.popUntil((ruta) => ruta.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _tema,
      builder: (context, modo, _) => _app(modo),
    );
  }

  Widget _app(ThemeMode modo) {
    return MaterialApp(
      navigatorKey: _navegador,
      debugShowCheckedModeBanner: false,
      title: AppConstants.appName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: modo,
      // Por encima del navegador: también la ven las hojas y los diálogos.
      builder: (context, child) => TemaScope(
        notifier: _tema,
        child: ConsultaScope(consulta: widget.consulta, child: child!),
      ),
      home: AccesoPage(
        sesion: widget.sesion,
        crearRepositorios: widget.crearRepositorios,
      ),
    );
  }
}
