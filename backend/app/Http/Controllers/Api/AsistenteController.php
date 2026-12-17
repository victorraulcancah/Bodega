<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\Interfaces\AsistenteServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** El asistente de la app. Es un GET: solo consulta. */
class AsistenteController extends Controller
{
    public function __invoke(Request $request, AsistenteServiceInterface $asistente): JsonResponse
    {
        $data = $request->validate([
            'pregunta' => ['nullable', 'string', 'max:300'],
            'anterior' => ['nullable', 'string', 'max:300'],
            'pantalla' => ['nullable', 'string', 'max:60'],
        ]);

        return response()->json(['data' => $asistente->responder(
            $request->user(),
            (string) ($data['pregunta'] ?? ''),
            (string) ($data['anterior'] ?? ''),
            (string) ($data['pantalla'] ?? ''),
        )]);
    }
}
