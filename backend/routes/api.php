<?php

use App\Http\Controllers\Api\Admin\EmpresaController;
use App\Http\Controllers\Api\Admin\SuscripcionController;
use App\Http\Controllers\Api\AuthController;
use Illuminate\Support\Facades\Route;

Route::post('auth/login', [AuthController::class, 'login'])->middleware('throttle:6,1');

Route::middleware('auth:sanctum')->group(function () {
    // Cerrar sesión se permite aunque el alquiler haya vencido.
    Route::post('auth/logout', [AuthController::class, 'logout']);

    // Todo lo demás exige acceso vigente. Las rutas de las bodegas van aquí.
    Route::middleware('acceso.vigente')->group(function () {
        Route::get('auth/me', [AuthController::class, 'me']);

        Route::middleware('rol:superadmin')->prefix('admin')->group(function () {
            Route::get('empresas/resumen', [EmpresaController::class, 'resumen']);
            Route::apiResource('empresas', EmpresaController::class)->except('destroy');
            Route::patch('empresas/{empresa}/estado', [EmpresaController::class, 'cambiarEstado']);
            Route::get('empresas/{empresa}/suscripciones', [SuscripcionController::class, 'index']);
            Route::post('empresas/{empresa}/suscripciones', [SuscripcionController::class, 'store']);
        });
    });
});
