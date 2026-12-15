<?php

namespace App\Http\Middleware;

use App\Exceptions\AccesoDenegadoException;
use App\Support\Planes;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** Deja pasar solo si el plan de la bodega incluye la función (por ejemplo "credito"). */
class VerificarFuncion
{
    public function handle(Request $request, Closure $next, string $funcion): Response
    {
        $empresa = $request->user()->empresa;

        if ($empresa !== null && ! Planes::tiene($empresa, $funcion)) {
            $plan = Planes::de($empresa)['nombre'];

            throw new AccesoDenegadoException(
                'plan_sin_funcion',
                "Tu plan {$plan} no incluye esta función. Pide cambiar de plan.",
            );
        }

        return $next($request);
    }
}
