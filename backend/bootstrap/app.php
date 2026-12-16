<?php

use App\Http\Middleware\AvisarCambios;
use App\Http\Middleware\HandleInertiaRequests;
use App\Http\Middleware\ProtegerCookie;
use App\Http\Middleware\VerificarAcceso;
use App\Http\Middleware\VerificarFuncion;
use App\Http\Middleware\VerificarPermiso;
use App\Http\Middleware\VerificarRol;
use App\Support\CookieToken;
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
    // Autoriza los canales privados de tiempo real en /api/broadcasting/auth.
    ->withBroadcasting(
        __DIR__.'/../routes/channels.php',
        ['prefix' => 'api', 'middleware' => ['api', 'auth:api', 'acceso.vigente']],
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->alias([
            'acceso.vigente' => VerificarAcceso::class,
            'avisa.cambios' => AvisarCambios::class,
            'rol' => VerificarRol::class,
            'permiso' => VerificarPermiso::class,
            'funcion' => VerificarFuncion::class,
        ]);

        $middleware->web(append: [HandleInertiaRequests::class]);
        $middleware->api(prepend: [ProtegerCookie::class]);

        // El JWT ya va firmado: se lee tal cual, igual en pantallas y en la API.
        $middleware->encryptCookies(except: [CookieToken::NOMBRE]);

        // Sin sesión: la API responde 401 y las pantallas llevan al login.
        $middleware->redirectGuestsTo(fn (Request $request) => $request->is('api/*') ? null : '/login');
        $middleware->redirectUsersTo('/admin');
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request) => $request->is('api/*') || $request->expectsJson(),
        );
    })->create();
