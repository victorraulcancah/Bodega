import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/repositorios.dart';
import '../../domain/entities/facturacion.dart';
import '../../domain/entities/gestion.dart';
import '../../domain/entities/sesion.dart';
import '../../domain/repositories/contactos_repository.dart';
import '../../domain/repositories/facturacion_repository.dart';
import '../../domain/repositories/sesion_repository.dart';
import '../components/components.dart';
import '../guias/centro_ayuda.dart';
import '../guias/consultas.dart';
import '../guias/guias.dart';
import '../guias/recorrido.dart';
import '../modules/app_modulo.dart';
import '../modules/modulos.dart';
import '../widgets/elegir_contacto.dart';
import '../widgets/menu_lateral.dart';
import '../widgets/salida.dart';
import '../widgets/selector_apariencia.dart';
import 'almacen_page.dart';
import 'caja_page.dart';
import 'compras_page.dart';
import 'comprobantes_page.dart';
import 'contactos_page.dart';
import 'cuentas_page.dart';
import 'dashboard_page.dart';
import 'estado_cuenta_page.dart';
import 'estados_cuenta_page.dart';
import 'facturacion_page.dart';
import 'ganancias_page.dart';
import 'kardex_page.dart';
import 'mas_modulos_page.dart';
import 'medios_pago_page.dart';
import 'modulo_page.dart';
import 'nueva_venta_page.dart';
import 'perfil_page.dart';
import 'precios_page.dart';
import 'producto_form_page.dart';
import 'productos_page.dart';
import 'recepcion_compras_page.dart';
import 'recepcion_page.dart';
import 'roles_page.dart';
import 'usuarios_page.dart';
import 'ventas_page.dart';

/// Cuántos lugares tiene la barra inferior del celular; si hay más módulos, el
/// último es "Más".
const _maxEnBarra = 5;

/// Contenedor principal: la navegación y el módulo abierto. Muestra solo los
/// módulos y acciones que permite el rol. No tiene barra superior: cada módulo
/// pone su encabezado (`AppPageHeader`).
class MainShellPage extends StatefulWidget {
  final Usuario usuario;
  final SesionRepository sesion;
  final Repositorios repositorios;
  final List<AppModulo> modulos;

  const MainShellPage({
    super.key,
    required this.usuario,
    required this.sesion,
    required this.repositorios,
    this.modulos = modulosApp,
  });

  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends State<MainShellPage> {
  int _index = 0;

  /// Muestra la lista "Más" en vez de un módulo.
  bool _mostrandoMas = false;
  final _llave = GlobalKey<ScaffoldState>();

  Usuario get _usuario => widget.usuario;
  Repositorios get _datos => widget.repositorios;

  @override
  void initState() {
    super.initState();
    // Se pide solo lo que el rol deja ver.
    if (_puedeAlguno(const [
      'productos.ver',
      'ventas.crear',
      'compras.crear',
      'almacen.ver',
      'kardex.ver',
      'lista-de-precios.ver',
    ])) {
      _datos.catalogo.cargar();
    }
    if (_usuario.puede('ventas.ver')) _datos.ventas.cargar();
    if (_usuario.puede('caja.ver')) _datos.caja.cargar();
    _datos.escuchar(_usuario);
  }

  bool _puedeAlguno(List<String> permisos) => permisos.any(_usuario.puede);

  /// Quien vende o cobra puede ver a los clientes.
  ContactosRepository? get _clientes =>
      _puedeAlguno(const ['clientes.ver', 'ventas.crear'])
      ? _datos.contactos
      : null;

  void _abrir(int index) {
    _llave.currentState?.closeDrawer();
    setState(() {
      _index = index;
      _mostrandoMas = false;
    });
  }

  /// Las guías de lo que esta persona puede hacer.
  List<Guia> _guias(List<AppModulo> modulos) => [
    for (final g in guiasApp)
      if (_usuario.puede(g.permiso) && modulos.any((m) => m.slug == g.modulo))
        g,
  ];

  /// Las preguntas sobre los datos que esta persona puede hacer.
  List<TipoConsulta> get _consultas => [
    for (final c in TipoConsulta.values)
      if (c.visiblePara(_usuario)) c,
  ];

  Future<void> _ayuda(List<AppModulo> modulos, String actual) async {
    final elegido = await abrirCentroAyuda(
      context,
      guias: _guias(modulos),
      consultas: _consultas,
      moduloActual: actual,
    );
    if (!mounted) return;
    switch (elegido) {
      case final Guia guia:
        _abrir(modulos.indexWhere((m) => m.slug == guia.modulo));
        RecorridoScope.de(context)?.iniciar(guia);
      case final TipoConsulta tipo:
        _empujar(ConsultaDatosPage(tipo: tipo, datos: _datos));
    }
  }

  void _empujar(Widget pagina) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => pagina));

  Future<void> _recibir({bool escanear = false}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RecepcionPage(
          catalogo: _datos.catalogo,
          compras: _datos.compras,
          puedeCrear: _usuario.puede('productos.crear'),
          escanearAlAbrir: escanear,
          contactos: _datos.contactos,
          puedeCrearProveedor: _usuario.puede('proveedores.crear'),
          medios: _datos.medios,
        ),
      ),
    );
    // Pudo pagarse con el efectivo del cajón.
    if (mounted && _usuario.puede('caja.ver')) _datos.caja.cargar();
  }

  void _nuevoProducto() =>
      _empujar(ProductoFormPage(catalogo: _datos.catalogo));

  bool get _puedeEmitir => _usuario.puede('comprobantes.emitir');

  /// Quien emite también ve lo que emite.
  FacturacionRepository? get _facturacion =>
      _puedeEmitir || _usuario.puede('comprobantes.ver')
      ? _datos.facturacion
      : null;

  NuevaVentaPage _mostrador({
    int? productoId,
    bool escanear = false,
    TipoComprobante? comprobante,
  }) => NuevaVentaPage(
    facturacion: _facturacion,
    puedeEmitir: _puedeEmitir,
    comprobante: comprobante,
    contactos: _clientes,
    puedeCrearCliente: _usuario.puede('clientes.crear'),
    puedeAnular: _usuario.puede('ventas.anular'),
    puedeEditar: _usuario.puede('ventas.editar'),
    catalogo: _datos.catalogo,
    ventas: _datos.ventas,
    medios: _datos.medios,
    caja: _usuario.puede('caja.ver') ? _datos.caja : null,
    puedeCrear: _usuario.puede('productos.crear'),
    puedeRebajar: _usuario.puede('ventas.rebajar'),
    puedeDescontar: _usuario.puede('ventas.descontar'),
    productoInicial: productoId,
    escanearAlAbrir: escanear,
  );

  void _vender({
    int? productoId,
    bool escanear = false,
    TipoComprobante? comprobante,
  }) => _empujar(
    _mostrador(
      productoId: productoId,
      escanear: escanear,
      comprobante: comprobante,
    ),
  );

  void _estadoDeCuenta(
    Contacto cliente, {
    bool anticipo = false,
    bool linea = false,
  }) => _empujar(
    EstadoCuentaPage(
      cuentas: _datos.cuentas,
      medios: _datos.medios,
      clienteId: cliente.id,
      nombre: cliente.nombre,
      puedeCobrar: _usuario.puede('cuentas-por-cobrar.cobrar'),
      puedeDarCredito: _usuario.puede('cuentas-por-cobrar.credito'),
      pedirAnticipo: anticipo,
      pedirLinea: linea,
    ),
  );

  /// Desde "Acciones" de Clientes: elegir a quién y abrir lo que se quería hacer.
  Future<void> _elegirCliente({bool linea = false}) async {
    final cliente = await elegirContacto(
      context,
      contactos: _datos.contactos,
      tipo: TipoContacto.cliente,
      puedeCrear: true,
    );
    if (cliente != null && mounted) {
      _estadoDeCuenta(cliente, anticipo: !linea, linea: linea);
    }
  }

  /// La pantalla de cada módulo. Los que aún no tienen la suya muestran la
  /// genérica.
  Widget _contenido(AppModulo modulo, List<AppModulo> visibles) {
    return switch (modulo.slug) {
      'dashboard' => DashboardPage(
        modulo: modulo,
        reportes: _datos.reportes,
        cambios: [
          if (_usuario.puede('ventas.ver')) _datos.ventas,
          if (_usuario.puede('caja.ver')) _datos.caja,
        ],
        visibles: {for (final m in visibles) m.slug},
        onAbrir: (slug) => _abrir(visibles.indexWhere((m) => m.slug == slug)),
        construidas: {
          'Nueva nota de venta': _vender,
          'Registrar compra': _recibir,
          'Nuevo producto': _nuevoProducto,
          if (_puedeEmitir && _usuario.puede('ventas.crear'))
            'Nueva boleta': () => _vender(comprobante: TipoComprobante.boleta),
        },
      ),
      'ventas' => VentasPage(
        modulo: modulo,
        ventas: _datos.ventas,
        onNuevaVenta: _usuario.puede('ventas.crear') ? _vender : null,
        facturacion: _facturacion,
        puedeEmitir: _puedeEmitir,
        puedeAnular: _usuario.puede('ventas.anular'),
        onEditar: _mostrador().alEditar,
        onCorregir: _usuario.puede('ventas.crear')
            ? _mostrador().alCorregir
            : null,
      ),
      'compras' => ComprasPage(
        modulo: modulo,
        compras: _datos.compras,
        medios: _datos.medios,
        puedeAnular: _usuario.puede('compras.anular'),
        onMoverCaja: _usuario.puede('caja.ver') ? _datos.caja.cargar : null,
        onRecibir: _usuario.puede('compras.crear') ? _recibir : null,
        onNuevoProveedor: _usuario.puede('proveedores.crear')
            ? () => editarContacto(
                context,
                contactos: _datos.contactos,
                tipo: TipoContacto.proveedor,
              )
            : null,
      ),
      'almacen' => AlmacenPage(
        modulo: modulo,
        catalogo: _datos.catalogo,
        puedeAjustar: _usuario.puede('almacen.ajustar'),
        onIngresar: _usuario.puede('compras.crear') ? _recibir : null,
      ),
      'recepcion-de-compras' => RecepcionComprasPage(
        modulo: modulo,
        compras: _datos.compras,
        puedeRecibir: _usuario.puede('compras.crear'),
        onRegistrar: _usuario.puede('compras.crear') ? _recibir : null,
      ),
      'kardex' => KardexPage(modulo: modulo, catalogo: _datos.catalogo),
      'lista-de-precios' => PreciosPage(
        modulo: modulo,
        catalogo: _datos.catalogo,
        puedeEditar: _puedeAlguno(const [
          'lista-de-precios.editar',
          'productos.editar',
        ]),
      ),
      'ganancias' => GananciasPage(modulo: modulo, reportes: _datos.reportes),
      'comprobantes' => ComprobantesPage(
        modulo: modulo,
        facturacion: _datos.facturacion,
        ventas: _datos.ventas,
        puedeEmitir: _puedeEmitir,
        puedeAnular: _usuario.puede('ventas.anular'),
      ),
      'clientes' || 'proveedores' => ContactosPage(
        modulo: modulo,
        contactos: _datos.contactos,
        tipo: modulo.slug == 'clientes'
            ? TipoContacto.cliente
            : TipoContacto.proveedor,
        puedeEditar: _usuario.puede('${modulo.slug}.crear'),
        onEstado:
            modulo.slug == 'clientes' &&
                _usuario.puede('cuentas-por-cobrar.ver') &&
                _usuario.tieneFuncion('credito')
            ? _estadoDeCuenta
            : null,
        onAnticipo:
            modulo.slug == 'clientes' &&
                _usuario.puede('cuentas-por-cobrar.cobrar')
            ? _elegirCliente
            : null,
        onLinea:
            modulo.slug == 'clientes' &&
                _usuario.puede('cuentas-por-cobrar.credito')
            ? () => _elegirCliente(linea: true)
            : null,
      ),
      'estado-de-cuenta' => EstadosCuentaPage(
        modulo: modulo,
        cuentas: _datos.cuentas,
        contactos: _datos.contactos,
        medios: _datos.medios,
        puedeCobrar: _usuario.puede('cuentas-por-cobrar.cobrar'),
        puedeDarCredito: _usuario.puede('cuentas-por-cobrar.credito'),
      ),
      'cuentas-por-cobrar' || 'cuentas-por-pagar' => CuentasPage(
        modulo: modulo,
        tipo: modulo.slug == TipoCuenta.cobrar.ruta
            ? TipoCuenta.cobrar
            : TipoCuenta.pagar,
        cuentas: _datos.cuentas,
        medios: _datos.medios,
        contactos: _datos.contactos,
        puedeAbonar: _usuario.puede(
          modulo.slug == TipoCuenta.cobrar.ruta
              ? 'cuentas-por-cobrar.cobrar'
              : 'cuentas-por-pagar.pagar',
        ),
        puedeDarCredito: _usuario.puede('cuentas-por-cobrar.credito'),
        conCredito: _usuario.tieneFuncion('credito'),
      ),
      'productos' => ProductosPage(
        modulo: modulo,
        catalogo: _datos.catalogo,
        compras: _usuario.puede('compras.crear') ? _datos.compras : null,
        puedeCrear: _usuario.puede('productos.crear'),
        verKardex: _usuario.puede('kardex.ver'),
        puedeEditar: _usuario.puede('productos.editar'),
        puedeAjustar: _usuario.puede('almacen.ajustar'),
        onVender: _usuario.puede('ventas.crear')
            ? (id) => _vender(productoId: id)
            : null,
      ),
      'caja' => CajaPage(
        modulo: modulo,
        caja: _datos.caja,
        puedeAbrir: _usuario.puede('caja.abrir'),
        puedeMover: _usuario.puede('caja.movimientos'),
      ),
      'metodos-de-pago' => MediosPagoPage(
        modulo: modulo,
        medios: _datos.medios,
        puedeCrear: _usuario.puede('metodos-de-pago.crear'),
      ),
      'facturacion' => FacturacionPage(
        modulo: modulo,
        facturacion: _datos.facturacion,
      ),
      'usuarios' => UsuariosPage(modulo: modulo, acceso: _datos.acceso),
      'roles' => RolesPage(modulo: modulo, acceso: _datos.acceso),
      'perfil' => PerfilPage(
        modulo: modulo,
        usuario: _usuario,
        sesion: widget.sesion,
      ),
      _ => ModuloPage(modulo: modulo),
    };
  }

  @override
  Widget build(BuildContext context) {
    final modulos = modulosPara(_usuario, widget.modulos);
    final index = _index.clamp(0, modulos.length - 1);
    final actual = modulos[index];
    void abrir(String slug) {
      final i = modulos.indexWhere((m) => m.slug == slug);
      if (i >= 0) _abrir(i);
    }

    // Cada quien elige: la barra de abajo o el menú lateral.
    final lateral = AparienciaScope.de(context)?.menuLateral ?? false;
    final fijo = AdaptiveScaffold.menuFijo(context);
    // En celular la barra muestra los primeros y un "Más" con el resto. En
    // tablet el riel los muestra todos.
    final conMas = !lateral && !fijo && modulos.length > _maxEnBarra;
    final enBarra = conMas ? _maxEnBarra - 1 : modulos.length;
    final mostrandoMas = conMas && _mostrandoMas;

    return AdaptiveScaffold(
      llave: _llave,
      menu: lateral
          ? MenuLateral(
              usuario: _usuario,
              modulos: modulos,
              actual: actual,
              onSelect: (m) {
                HapticFeedback.selectionClick();
                abrir(m.slug);
              },
            )
          : null,
      destinations: [
        for (final m in modulos.take(enBarra)) m.destino,
        if (conMas)
          const AppDestination(
            label: 'Más',
            icon: Icons.more_horiz,
            selectedIcon: Icons.more_horiz,
          ),
      ],
      selectedIndex: mostrandoMas || (conMas && index >= enBarra)
          ? enBarra
          : index,
      onDestinationSelected: (i) {
        HapticFeedback.selectionClick();
        if (conMas && i == enBarra) {
          setState(() => _mostrandoMas = true);
        } else {
          _abrir(i);
        }
      },
      body: PerfilScope(
        nombre: _usuario.nombre,
        rol: _usuario.rolNombre,
        onMenu: lateral && !fijo
            ? () => _llave.currentState?.openDrawer()
            : null,
        onAyuda: _guias(modulos).isEmpty && _consultas.isEmpty
            ? null
            : () => _ayuda(modulos, mostrandoMas ? '' : actual.slug),
        onPerfil: () => abrir('perfil'),
        onSalir: () => confirmarSalida(context, widget.sesion),
        child: AppFadeSwitcher(
          child: KeyedSubtree(
            key: ValueKey(mostrandoMas ? 'mas' : actual.slug),
            child: mostrandoMas
                ? MasModulosPage(
                    modulos: modulos.skip(enBarra).toList(),
                    actual: actual,
                    onSelect: (m) => abrir(m.slug),
                  )
                : _contenido(actual, modulos),
          ),
        ),
      ),
    );
  }
}
