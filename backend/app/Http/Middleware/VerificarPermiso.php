<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** Basta con tener uno de los permisos indicados. */
class VerificarPermiso
{
    public function handle(Request $request, Closure $next, string ...$permisos): Response
    {
        abort_unless(
            $request->user()->puede(...$permisos),
            403,
            'No tienes permiso para esta acción.',
        );

        return $next($request);
    }
}
