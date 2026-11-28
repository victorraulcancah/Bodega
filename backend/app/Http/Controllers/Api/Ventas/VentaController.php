<?php

namespace App\Http\Controllers\Api\Ventas;

use App\Enums\MedioPago;
use App\Http\Controllers\Controller;
use App\Http\Requests\Ventas\CotizarVentaRequest;
use App\Http\Requests\Ventas\StoreVentaRequest;
use App\Http\Resources\CotizacionLineaResource;
use App\Http\Resources\VentaResource;
use App\Models\Venta;
use App\Services\Interfaces\VentaServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Validation\Rule;

class VentaController extends Controller
{
    public function __construct(
        private readonly VentaServiceInterface $ventas,
    ) {}

    /** Las ventas y, en `resumen`, el total y la ganancia de lo filtrado. */
    public function index(Request $request): AnonymousResourceCollection
    {
        $filtros = $request->validate([
            'desde' => ['nullable', 'date_format:Y-m-d'],
            'hasta' => ['nullable', 'date_format:Y-m-d'],
            'medio_pago' => ['nullable', Rule::enum(MedioPago::class)],
            'por_pagina' => ['nullable', 'integer', 'min:1', 'max:100'],
        ]);

        $resumen = $this->ventas->resumen($filtros);

        if (! $request->user()->puede('ganancias.ver')) {
            $resumen['ganancia'] = null;
        }

        return VentaResource::collection($this->ventas->listar($filtros, (int) ($filtros['por_pagina'] ?? 20)))
            ->additional(['resumen' => $resumen]);
    }

    public function show(Venta $venta): VentaResource
    {
        return new VentaResource($this->ventas->detalle($venta));
    }

    public function cotizar(CotizarVentaRequest $request): JsonResponse
    {
        $cotizacion = $this->ventas->cotizar($request->user(), $request->validated());

        return response()->json(['data' => [
            'total' => $cotizacion['total'],
            'ganancia' => $request->user()->puede('ganancias.ver') ? $cotizacion['ganancia'] : null,
            'lineas' => CotizacionLineaResource::collection($cotizacion['lineas']),
        ]]);
    }

    /** 201 si se cobró; 200 si la referencia ya existía. */
    public function store(StoreVentaRequest $request): JsonResponse
    {
        $venta = $this->ventas->registrar($request->user(), $request->validated());

        return (new VentaResource($venta))
            ->response()
            ->setStatusCode($venta->wasRecentlyCreated ? 201 : 200);
    }
}
