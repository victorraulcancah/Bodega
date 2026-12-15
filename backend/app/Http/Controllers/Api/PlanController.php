<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\Interfaces\PlanServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** El plan de la bodega de quien ingresa y lo que ha usado de él. */
class PlanController extends Controller
{
    public function __invoke(Request $request, PlanServiceInterface $planes): JsonResponse
    {
        $empresa = $request->user()->empresa;
        abort_if($empresa === null, 404);

        return response()->json(['data' => $planes->resumen($empresa)]);
    }
}
