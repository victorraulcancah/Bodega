<?php

use App\Http\Controllers\Api\Acceso\EmpleadoController;
use App\Http\Controllers\Api\Acceso\RolController;
use App\Http\Controllers\Api\Admin\EmpresaController;
use App\Http\Controllers\Api\Admin\SuscripcionController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\Caja\CajaController;
use App\Http\Controllers\Api\Facturacion\ComprobanteController;
use App\Http\Controllers\Api\Facturacion\ConfiguracionController;
use App\Http\Controllers\Api\Inventario\ClasificacionController;
use App\Http\Controllers\Api\Inventario\CompraController;
use App\Http\Controllers\Api\Inventario\ProductoController;
use App\Http\Controllers\Api\Pagos\MedioPagoController;
use App\Http\Controllers\Api\Ventas\VentaController;
use Illuminate\Support\Facades\Route;

Route::post('auth/login', [AuthController::class, 'login'])->middleware('throttle:6,1');

// Sin auth:api: sirven también con el token recién expirado.
Route::post('auth/refresh', [AuthController::class, 'refresh'])->middleware('throttle:30,1');
Route::post('auth/logout', [AuthController::class, 'logout'])->middleware('throttle:30,1');

// Todo lo demás exige token y acceso vigente. Las rutas de las bodegas van aquí.
Route::middleware(['auth:api', 'acceso.vigente'])->group(function () {
    Route::get('auth/me', [AuthController::class, 'me']);
    Route::put('auth/perfil', [AuthController::class, 'actualizarPerfil']);
    Route::put('auth/password', [AuthController::class, 'cambiarClave'])->middleware('throttle:6,1');

    Route::middleware('rol:superadmin')->prefix('admin')->group(function () {
        Route::get('empresas/resumen', [EmpresaController::class, 'resumen']);
        Route::apiResource('empresas', EmpresaController::class)->except('destroy');
        Route::patch('empresas/{empresa}/estado', [EmpresaController::class, 'cambiarEstado']);
        Route::get('empresas/{empresa}/suscripciones', [SuscripcionController::class, 'index']);
        Route::post('empresas/{empresa}/suscripciones', [SuscripcionController::class, 'store']);
    });

    // Datos SUNAT, certificado y series: solo el dueño.
    Route::middleware('rol:dueno')->prefix('facturacion')->group(function () {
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
    Route::middleware('permiso:productos.ver,ventas.crear,compras.crear')->group(function () {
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

    Route::controller(VentaController::class)->prefix('ventas')->group(function () {
        Route::post('{venta}/comprobante', 'emitirComprobante')
            ->middleware(['permiso:comprobantes.emitir', 'throttle:60,1']);
        Route::middleware('permiso:ventas.ver')->group(function () {
            Route::get('/', 'index');
            Route::get('{venta}', 'show');
        });
        Route::middleware('permiso:ventas.crear')->group(function () {
            Route::post('/', 'store')->middleware('throttle:120,1');
            Route::post('cotizar', 'cotizar');
        });
    });

    Route::controller(CompraController::class)->prefix('compras')->group(function () {
        Route::middleware('permiso:compras.ver')->group(function () {
            Route::get('/', 'index');
            Route::get('{compra}', 'show');
        });
        Route::middleware('permiso:compras.crear')->group(function () {
            Route::post('/', 'store')->middleware('throttle:60,1');
            Route::post('cotizar', 'cotizar');
        });
    });

    // Medios de pago: quien vende necesita la lista; administrarlos pide permiso.
    Route::get('medios-pago', [MedioPagoController::class, 'index'])
        ->middleware('permiso:metodos-de-pago.ver,ventas.crear');
    Route::middleware('permiso:metodos-de-pago.crear')->group(function () {
        Route::post('medios-pago', [MedioPagoController::class, 'store']);
        Route::put('medios-pago/{medio}', [MedioPagoController::class, 'update']);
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
