<?php

use Illuminate\Support\Facades\Route;
use Inertia\Inertia;

/*
| Rutas web: solo abren las pantallas (Inertia). Los datos, el inicio de sesión
| y los cambios van por la API REST (routes/api.php). El JWT llega en la cookie.
*/

Route::redirect('/', '/admin');

Route::inertia('/login', 'Auth/Login')->middleware('guest')->name('login');

// Panel del proveedor de la plataforma.
Route::middleware(['auth', 'acceso.vigente', 'rol:superadmin'])->prefix('admin')->name('admin.')->group(function () {
    Route::inertia('/', 'Admin/Empresas/Index')->name('empresas.index');

    Route::get('/empresas/{empresa}', fn (int $empresa) => Inertia::render('Admin/Empresas/Show', ['empresaId' => $empresa]))
        ->whereNumber('empresa')
        ->name('empresas.show');
});
