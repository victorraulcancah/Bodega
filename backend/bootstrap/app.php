<?php

use App\Http\Middleware\HandleInertiaRequests;
use App\Http\Middleware\VerificarAcceso;
use App\Http\Middleware\VerificarRol;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->alias([
            'acceso.vigente' => VerificarAcceso::class,
            'rol' => VerificarRol::class,
        ]);

        $middleware->web(append: [HandleInertiaRequests::class]);

        // El panel usa la API con la sesión del navegador (cookie); la app móvil, con token.
        $middleware->statefulApi();

        // Sin sesión: la API responde 401 y las pantallas llevan al login.
        $middleware->redirectGuestsTo(fn (Request $request) => $request->is('api/*') ? null : '/login');
        $middleware->redirectUsersTo('/admin');
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*') || $request->expectsJson(),
        );
    })->create();
