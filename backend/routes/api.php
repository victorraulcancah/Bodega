<?php

use App\Http\Controllers\Api\Acceso\EmpleadoController;
use App\Http\Controllers\Api\Acceso\RolController;
use App\Http\Controllers\Api\Admin\EmpresaController;
use App\Http\Controllers\Api\Admin\SuscripcionController;
use App\Http\Controllers\Api\AsistenteController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\Caja\CajaController;
use App\Http\Controllers\Api\ConsultaController;
use App\Http\Controllers\Api\ContactoController;
use App\Http\Controllers\Api\CreditoController;
use App\Http\Controllers\Api\CuentaController;
use App\Http\Controllers\Api\Facturacion\ComprobanteController;
use App\Http\Controllers\Api\Facturacion\ConfiguracionController;
use App\Http\Controllers\Api\Inventario\ClasificacionController;
use App\Http\Controllers\Api\Inventario\CompraController;
use App\Http\Controllers\Api\Inventario\ProductoController;
use App\Http\Controllers\Api\Pagos\MedioPagoController;
use App\Http\Controllers\Api\PlanController;
use App\Http\Controllers\Api\ReporteController;
use App\Http\Controllers\Api\TiempoRealController;
use App\Http\Controllers\Api\Ventas\VentaController;
use Illuminate\Support\Facades\Route;

Route::post('auth/login', [AuthController::class, 'login'])->middleware('throttle:6,1');

// Sin auth:api: sirven también con el token recién expirado.
Route::post('auth/refresh', [AuthController::class, 'refresh'])->middleware('throttle:30,1');
Route::post('auth/logout', [AuthController::class, 'logout'])->middleware('throttle:30,1');

// Todo lo demás exige token y acceso vigente. Las rutas de las bodegas van aquí.
Route::middleware(['auth:api', 'acceso.vigente', 'avisa.cambios'])->group(function () {
    Route::get('auth/me', [AuthController::class, 'me']);
    Route::put('auth/perfil', [AuthController::class, 'actualizarPerfil']);
    Route::put('auth/password', [AuthController::class, 'cambiarClave'])->middleware('throttle:6,1');
    Route::get('tiempo-real', TiempoRealController::class);
    Route::get('plan', PlanController::class);
    // Contesta según los permisos de quien pregunta.
    Route::get('asistente', AsistenteController::class)->middleware('throttle:60,1');

    Route::middleware('rol:superadmin')->prefix('admin')->group(function () {
        Route::get('documentos/{numero}', ConsultaController::class)->middleware('throttle:30,1');
        Route::get('empresas/resumen', [EmpresaController::class, 'resumen']);
        Route::apiResource('empresas', EmpresaController::class)->except('destroy');
        Route::patch('empresas/{empresa}/estado', [EmpresaController::class, 'cambiarEstado']);
        Route::get('empresas/{empresa}/suscripciones', [SuscripcionController::class, 'index']);
        Route::post('empresas/{empresa}/suscripciones', [SuscripcionController::class, 'store']);
    });

    // Autocompletar por DNI o RUC: para quien registra clientes, proveedores o vende.
    Route::get('documentos/{numero}', ConsultaController::class)->middleware([
        'permiso:ventas.crear,comprobantes.emitir,clientes.crear,proveedores.crear,compras.crear',
        'throttle:30,1',
    ]);

    // Datos SUNAT, certificado y series: solo el dueño.
    Route::middleware('rol:dueno')->prefix('facturacion')->group(function () {
        Route::get('ubigeos', [ConfiguracionController::class, 'ubigeos']);
        Route::get('configuracion', [ConfiguracionController::class, 'show']);
        Route::post('configuracion', [ConfiguracionController::class, 'store']);
        Route::get('series', [ConfiguracionController::class, 'series']);
        Route::post('series', [ConfiguracionController::class, 'guardarSerie']);
    });

    // Emisión y consulta de comprobantes. Cada empresa ve solo lo suyo.
    Route::get('facturacion/catalogos', [ComprobanteController::class, 'catalogos'])
        ->middleware('permiso:comprobantes.ver,comprobantes.emitir');

    Route::controller(ComprobanteController::class)->prefix('comprobantes')->group(function () {
        // Quien emite también imprime lo que acaba de emitir.
        Route::get('{comprobante}/pdf', 'pdf')->middleware('permiso:comprobantes.ver,comprobantes.emitir');

        Route::middleware('permiso:comprobantes.ver')->group(function () {
            Route::get('/', 'index');
            Route::get('{comprobante}', 'show');
            Route::get('{comprobante}/xml', 'xml');
            Route::get('{comprobante}/cdr', 'cdr');
        });
        Route::middleware('permiso:comprobantes.emitir')->group(function () {
            Route::post('/', 'store')->middleware('throttle:60,1');
            Route::post('{comprobante}/enviar', 'enviar')->middleware('throttle:30,1');
        });
    });

    Route::post('notas', [ComprobanteController::class, 'storeNota'])
        ->middleware(['permiso:comprobantes.emitir', 'throttle:60,1']);

    // Catálogo: lo consulta quien lo ve, quien vende o quien compra.
    Route::middleware('permiso:productos.ver,ventas.crear,compras.crear,almacen.ver,lista-de-precios.ver,kardex.ver')->group(function () {
        Route::get('clasificaciones', [ClasificacionController::class, 'index']);
        Route::get('productos', [ProductoController::class, 'index']);
        Route::get('productos/codigo/{codigo}', [ProductoController::class, 'porCodigo']);
        Route::get('productos/{producto}', [ProductoController::class, 'show']);
    });

    Route::get('productos/{producto}/movimientos', [ProductoController::class, 'movimientos'])
        ->middleware('permiso:kardex.ver');

    Route::middleware('permiso:productos.crear')->group(function () {
        Route::post('clasificaciones', [ClasificacionController::class, 'store']);
        Route::post('productos', [ProductoController::class, 'store']);
        Route::put('presentaciones/{presentacion}/codigo', [ProductoController::class, 'asignarCodigo']);
    });

    Route::middleware('permiso:productos.editar')->group(function () {
        Route::put('productos/{producto}', [ProductoController::class, 'update']);
        Route::delete('productos/{producto}', [ProductoController::class, 'destroy']);
        Route::put('clasificaciones/{clasificacion}', [ClasificacionController::class, 'update']);
        Route::delete('clasificaciones/{clasificacion}', [ClasificacionController::class, 'destroy']);
    });

    // Almacén, kardex y precios.
    Route::put('presentaciones/{presentacion}/precio', [ProductoController::class, 'precio'])
        ->middleware('permiso:lista-de-precios.editar,productos.editar');
    Route::get('almacen/resumen', [ProductoController::class, 'almacen'])->middleware('permiso:almacen.ver');
    Route::post('productos/{producto}/ajustes', [ProductoController::class, 'ajustar'])
        ->middleware('permiso:almacen.ajustar');
    Route::get('movimientos', [ProductoController::class, 'kardex'])->middleware('permiso:kardex.ver');

    // Clientes: quien vende o cobra necesita la lista.
    Route::controller(ContactoController::class)->group(function () {
        foreach ([
            ['clientes', 'cliente', 'clientes.ver,ventas.crear,cuentas-por-cobrar.ver'],
            ['proveedores', 'proveedor', 'proveedores.ver,compras.crear,cuentas-por-pagar.ver'],
        ] as [$ruta, $tipo, $lectura]) {
            Route::get($ruta, 'index')->defaults('tipo', $tipo)->middleware("permiso:{$lectura}");
            Route::middleware("permiso:{$ruta}.crear")->group(function () use ($ruta, $tipo) {
                Route::post($ruta, 'store')->defaults('tipo', $tipo);
                Route::put("{$ruta}/{contacto}", 'update')->defaults('tipo', $tipo);
                Route::delete("{$ruta}/{contacto}", 'destroy')->defaults('tipo', $tipo);
            });
        }
    });

    // Estado de cuenta, anticipos y línea de crédito de un cliente.
    Route::controller(CreditoController::class)->prefix('clientes/{contacto}')->middleware('funcion:credito')->group(function () {
        Route::middleware('permiso:cuentas-por-cobrar.ver')->group(function () {
            Route::get('estado-de-cuenta', 'estado');
            Route::get('estado-de-cuenta/pdf', 'pdf');
        });
        Route::put('linea-de-credito', 'linea')->middleware('permiso:cuentas-por-cobrar.credito');
        Route::middleware('permiso:cuentas-por-cobrar.cobrar')->group(function () {
            Route::post('anticipos', 'anticipar');
            Route::post('devoluciones', 'devolver');
        });
    });

    Route::controller(CuentaController::class)->group(function () {
        Route::get('cuentas-por-cobrar', 'porCobrar')->middleware('permiso:cuentas-por-cobrar.ver');
        Route::post('cuentas-por-cobrar/cobros', 'cobrar')->middleware('permiso:cuentas-por-cobrar.cobrar');
        Route::get('cuentas-por-pagar', 'porPagar')->middleware('permiso:cuentas-por-pagar.ver');
        Route::middleware('permiso:cuentas-por-pagar.pagar')->group(function () {
            Route::post('cuentas-por-pagar/pagos', 'pagar');
            Route::post('cuentas-por-pagar/deudas', 'crearDeuda');
            Route::delete('cuentas-por-pagar/deudas/{deuda}', 'anularDeuda');
        });
        // El permiso depende de si es un cobro o un pago: lo revisa el servicio.
        Route::put('abonos/{abono}', 'editarAbono');
        Route::post('abonos/{abono}/anular', 'anularAbono');
    });

    Route::get('reportes/ganancias', [ReporteController::class, 'ganancias'])->middleware('permiso:ganancias.ver');
    Route::get('reportes/dashboard', [ReporteController::class, 'dashboard'])->middleware('permiso:dashboard.ver');

    Route::controller(VentaController::class)->prefix('ventas')->group(function () {
        Route::post('{venta}/comprobante', 'emitirComprobante')
            ->middleware(['permiso:comprobantes.emitir', 'throttle:60,1']);
        Route::middleware('permiso:ventas.ver')->group(function () {
            Route::get('/', 'index');
            Route::get('de-cliente/{contacto}', 'deCliente');
            Route::get('{venta}', 'show');
        });
        Route::middleware('permiso:ventas.crear')->group(function () {
            Route::post('/', 'store')->middleware('throttle:120,1');
            Route::post('cotizar', 'cotizar');
        });
        Route::post('{venta}/anular', 'anular')->middleware('permiso:ventas.anular');
        Route::middleware('permiso:ventas.editar')->group(function () {
            Route::put('{venta}', 'update');
            Route::post('{venta}/cotizar', 'cotizarCorreccion');
        });
        // Quien vende imprime lo que acaba de cobrar.
        Route::get('{venta}/pdf', 'pdf')->middleware('permiso:ventas.ver,ventas.crear');
    });

    Route::controller(CompraController::class)->prefix('compras')->group(function () {
        Route::middleware('permiso:compras.ver')->group(function () {
            Route::get('/', 'index');
            Route::get('{compra}', 'show');
        });
        Route::middleware('permiso:compras.crear')->group(function () {
            Route::post('/', 'store')->middleware('throttle:60,1');
            Route::post('cotizar', 'cotizar');
            Route::post('{compra}/recibir', 'recibir');
            Route::post('{compra}/finalizar', 'finalizar');
        });
        Route::middleware('permiso:compras.anular')->group(function () {
            Route::post('{compra}/anular', 'anular');
            Route::post('{compra}/devolver', 'devolver');
            Route::post('{compra}/reembolso', 'reembolso');
        });
    });

    // Medios de pago: quien vende necesita la lista; administrarlos pide permiso.
    Route::get('medios-pago', [MedioPagoController::class, 'index'])
        ->middleware('permiso:metodos-de-pago.ver,ventas.crear,compras.crear,compras.anular');
    Route::middleware('permiso:metodos-de-pago.crear')->group(function () {
        Route::post('medios-pago', [MedioPagoController::class, 'store']);
        Route::put('medios-pago/{medio}', [MedioPagoController::class, 'update']);
        Route::delete('medios-pago/{medio}', [MedioPagoController::class, 'destroy']);
    });

    Route::controller(CajaController::class)->group(function () {
        Route::middleware('permiso:caja.ver')->group(function () {
            Route::get('caja', 'actual');
            Route::get('cajas', 'index');
            Route::get('cajas/{caja}', 'show');
        });
        Route::middleware('permiso:caja.abrir')->group(function () {
            Route::post('caja/abrir', 'abrir');
            Route::post('caja/cerrar', 'cerrar');
        });
        Route::post('caja/movimientos', 'mover')->middleware('permiso:caja.movimientos');
        Route::post('caja/movimientos/{movimiento}/anular', 'anularMovimiento')->middleware('permiso:caja.movimientos');
    });

    // Roles y usuarios de la bodega: solo el dueño reparte permisos.
    Route::middleware('rol:dueno')->group(function () {
        Route::get('permisos', [RolController::class, 'permisos']);
        Route::get('roles', [RolController::class, 'index']);
        Route::post('roles', [RolController::class, 'store']);
        Route::put('roles/{rol}', [RolController::class, 'update']);
        Route::delete('roles/{rol}', [RolController::class, 'destroy']);
        Route::get('usuarios', [EmpleadoController::class, 'index']);
        Route::post('usuarios', [EmpleadoController::class, 'store'])->middleware('throttle:30,1');
        Route::put('usuarios/{usuario}', [EmpleadoController::class, 'update']);
    });
});
