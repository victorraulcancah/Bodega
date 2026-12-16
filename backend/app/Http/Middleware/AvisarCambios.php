<?php

namespace App\Http\Middleware;

use App\Services\Interfaces\NotificadorInterface;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Cuando una petición guarda, cambia o borra algo de una bodega, avisa en vivo
 * a sus teléfonos. Vale para todos los módulos, también los que se agreguen.
 */
class AvisarCambios
{
    public function __construct(private readonly NotificadorInterface $notificador) {}

    public function handle(Request $request, Closure $next): Response
    {
        return $next($request);
    }

    /** Se avisa después de responder, para no hacer esperar a quien guardó. */
    public function terminate(Request $request, Response $response): void
    {
        if ($request->isMethodSafe() || ! $response->isSuccessful()) {
            return;
        }

        // Cotizar solo calcula, y lo de auth es de la sesión de cada uno.
        if ($request->is('api/auth/*', 'api/admin/*', 'api/*/cotizar')) {
            return;
        }

        $empresaId = $request->user()?->empresa_id;
        if ($empresaId === null) {
            return;
        }

        $this->notificador->datosActualizados((int) $empresaId, $request->segment(2) ?? '');
    }
}
