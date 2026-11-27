<?php

namespace App\Http\Middleware;

use App\Services\Interfaces\VerificadorAccesoInterface;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** Se revisa en cada petición: al vencer el alquiler se corta el acceso. */
class VerificarAcceso
{
    public function __construct(
        private readonly VerificadorAccesoInterface $acceso,
    ) {}

    public function handle(Request $request, Closure $next): Response
    {
        $this->acceso->verificar($request->user());

        return $next($request);
    }
}
