<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\Interfaces\ReporteServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ReporteController extends Controller
{
    public function __construct(
        private readonly ReporteServiceInterface $reportes,
    ) {}

    /** Sin fechas, el mes en curso. */
    public function ganancias(Request $request): JsonResponse
    {
        $datos = $request->validate([
            'desde' => ['nullable', 'date_format:Y-m-d'],
            'hasta' => ['nullable', 'date_format:Y-m-d', 'after_or_equal:desde'],
        ]);

        return response()->json(['data' => $this->reportes->ganancias(
            $datos['desde'] ?? today()->startOfMonth()->toDateString(),
            $datos['hasta'] ?? today()->toDateString(),
        )]);
    }

    public function dashboard(Request $request): JsonResponse
    {
        return response()->json(['data' => $this->reportes->resumen($request->user())]);
    }
}
