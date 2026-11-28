<?php

use App\Http\Controllers\Api\Admin\EmpresaController;
use App\Http\Controllers\Api\Admin\SuscripcionController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\Facturacion\ComprobanteController;
use App\Http\Controllers\Api\Facturacion\ConfiguracionController;
use App\Http\Controllers\Api\Inventario\ClasificacionController;
use App\Http\Controllers\Api\Inventario\CompraController;
use App\Http\Controllers\Api\Inventario\ProductoController;
use App\Http\Controllers\Api\Ventas\VentaController;
use Illuminate\Support\Facades\Route;

Route::post('auth/login', [AuthController::class, 'login'])->middleware('throttle:6,1');

// Sin auth:api: sirven también con el token recién expirado.
Route::post('auth/refresh', [AuthController::class, 'refresh'])->middleware('throttle:30,1');
Route::post('auth/logout', [AuthController::class, 'logout'])->middleware('throttle:30,1');

// Todo lo demás exige token y acceso vigente. Las rutas de las bodegas van aquí.
Route::middleware(['auth:api', 'acceso.vigente'])->group(function () {
    Route::get('auth/me', [AuthController::class, 'me']);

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

    // Emisión y consulta: dueño y vendedores. Cada empresa ve solo lo suyo.
    Route::middleware('rol:dueno,vendedor')->group(function () {
        Route::get('facturacion/catalogos', [ComprobanteController::class, 'catalogos']);

        Route::controller(ComprobanteController::class)->prefix('comprobantes')->group(function () {
            Route::get('/', 'index');
            Route::post('/', 'store')->middleware('throttle:60,1');
            Route::get('{comprobante}', 'show');
            Route::post('{comprobante}/enviar', 'enviar')->middleware('throttle:30,1');
            Route::get('{comprobante}/pdf', 'pdf');
            Route::get('{comprobante}/xml', 'xml');
            Route::get('{comprobante}/cdr', 'cdr');
        });

        Route::post('notas', [ComprobanteController::class, 'storeNota'])->middleware('throttle:60,1');
    });

    // Catálogo y ventas: consultar y vender, dueño y vendedores.
    Route::middleware('rol:dueno,vendedor')->group(function () {
        Route::get('clasificaciones', [ClasificacionController::class, 'index']);

        Route::controller(ProductoController::class)->prefix('productos')->group(function () {
            Route::get('/', 'index');
            Route::get('codigo/{codigo}', 'porCodigo');
            Route::get('{producto}', 'show');
            Route::get('{producto}/movimientos', 'movimientos');
        });

        Route::controller(VentaController::class)->prefix('ventas')->group(function () {
            Route::get('/', 'index');
            Route::post('/', 'store')->middleware('throttle:120,1');
            Route::post('cotizar', 'cotizar');
            Route::get('{venta}', 'show');
        });
    });

    // Lo que cambia el catálogo o los costos: solo el dueño.
    Route::middleware('rol:dueno')->group(function () {
        Route::post('clasificaciones', [ClasificacionController::class, 'store']);
        Route::post('productos', [ProductoController::class, 'store']);
        Route::put('presentaciones/{presentacion}/codigo', [ProductoController::class, 'asignarCodigo']);

        Route::controller(CompraController::class)->prefix('compras')->group(function () {
            Route::get('/', 'index');
            Route::post('/', 'store')->middleware('throttle:60,1');
            Route::post('cotizar', 'cotizar');
            Route::get('{compra}', 'show');
        });
    });
});
