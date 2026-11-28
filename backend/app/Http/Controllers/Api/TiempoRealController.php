<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Lo que la app necesita para escuchar los cambios de su bodega en vivo. */
class TiempoRealController extends Controller
{
    /** `data` es null si el tiempo real no está configurado. */
    public function __invoke(Request $request): JsonResponse
    {
        $reverb = config('broadcasting.connections.reverb');
        $empresa = $request->user()->empresa_id;

        if (config('broadcasting.default') !== 'reverb' || blank($reverb['key'] ?? null) || $empresa === null) {
            return response()->json(['data' => null]);
        }

        // El servidor es el mismo de la API: la app solo necesita puerto y clave.
        // La clave de la aplicación es pública; el canal privado pide permiso.
        return response()->json(['data' => [
            'clave' => $reverb['key'],
            'puerto' => (int) $reverb['options']['port'],
            'seguro' => $reverb['options']['scheme'] === 'https',
            'canal' => "private-empresa.{$empresa}",
        ]]);
    }
}
