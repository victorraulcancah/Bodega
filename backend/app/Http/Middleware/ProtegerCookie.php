<?php

namespace App\Http\Middleware;

use App\Support\CookieToken;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Defensa contra CSRF para quien se identifica con la cookie: los cambios deben
 * traer una cabecera que otro sitio web no puede añadir a una petición.
 * La app móvil envía su token en Authorization y no se ve afectada.
 */
class ProtegerCookie
{
    public function handle(Request $request, Closure $next): Response
    {
        $usaCookie = $request->bearerToken() === null && $request->cookie(CookieToken::NOMBRE) !== null;

        abort_if(
            $usaCookie && ! $request->isMethodSafe() && ! $request->ajax(),
            403,
            'Petición no permitida.',
        );

        return $next($request);
    }
}
