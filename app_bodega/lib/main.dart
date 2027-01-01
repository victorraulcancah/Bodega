import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/constants/app_constants.dart';
import 'core/network/api_client.dart';
import 'core/security/huella.dart';
import 'core/storage/almacen.dart';
import 'data/api/consulta_api.dart';
import 'data/api/sesion_api.dart';
import 'data/copia_en_archivo.dart';
import 'data/repositorios.dart';
import 'domain/repositories/consulta_repository.dart';
import 'domain/repositories/sesion_repository.dart';
import 'presentation/guias/recorrido.dart';
import 'presentation/pages/acceso_page.dart';
import 'presentation/state/control_apariencia.dart';
import 'presentation/widgets/campo_documento.dart';
import 'presentation/widgets/selector_apariencia.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final almacen = AlmacenSeguro();
  final api = ApiClient(almacen: almacen);
  runApp(
    MyApp(
      apariencia: ControlApariencia(almacen)..restaurar(),
      sesion: SesionApi(api, huella: HuellaDelSistema()),
      crearRepositorios: () =>
          Repositorios.api(api, copia: CopiaEnArchivo()),
      consulta: ConsultaApi(api),
    ),
  );
}

class MyApp extends StatefulWidget {
  final SesionRepository sesion;
  final Repositorios Function() crearRepositorios;

  /// Autocompletar por DNI o RUC; null: se escribe a mano.
  final ConsultaRepository? consulta;

  /// El tema y dónde va el menú; null: barra abajo y el tema del teléfono.
  final ControlApariencia? apariencia;

  const MyApp({
    super.key,
    this.apariencia,
    required this.sesion,
    required this.crearRepositorios,
    this.consulta,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navegador = GlobalKey<NavigatorState>();
  late final _apariencia = widget.apariencia ?? ControlApariencia();
  final _recorrido = Recorrido();

  @override
  void initState() {
    super.initState();
    widget.sesion.addListener(_alCambiarSesion);
    widget.sesion.restaurar();
  }

  @override
  void dispose() {
    widget.sesion.removeListener(_alCambiarSesion);
    _recorrido.dispose();
    super.dispose();
  }

  /// Sin sesión no queda ninguna pantalla abierta encima de la entrada.
  void _alCambiarSesion() {
    if (widget.sesion.usuario == null) {
      _recorrido.salir();
      _navegador.currentState?.popUntil((ruta) => ruta.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _apariencia,
      builder: (context, _) => _app(_apariencia.tema),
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
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('en'), Locale('es')],
      // Por encima del navegador: también la ven las hojas y los diálogos.
      builder: (context, child) => AparienciaScope(
        notifier: _apariencia,
        child: ConsultaScope(
          consulta: widget.consulta,
          child: RecorridoScope(
            recorrido: _recorrido,
            child: CapaRecorrido(recorrido: _recorrido, child: child!),
          ),
        ),
      ),
      home: AccesoPage(
        sesion: widget.sesion,
        crearRepositorios: widget.crearRepositorios,
      ),
    );
  }
}
