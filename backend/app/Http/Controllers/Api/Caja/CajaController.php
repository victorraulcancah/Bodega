<?php

namespace App\Http\Controllers\Api\Caja;

use App\Http\Controllers\Controller;
use App\Http\Requests\Caja\AbrirCajaRequest;
use App\Http\Requests\Caja\CerrarCajaRequest;
use App\Http\Requests\Caja\MovimientoCajaRequest;
use App\Http\Resources\CajaCerradaResource;
use App\Http\Resources\CajaResource;
use App\Models\Caja;
use App\Models\CajaMovimiento;
use App\Services\Interfaces\CajaServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class CajaController extends Controller
{
    public function __construct(
        private readonly CajaServiceInterface $cajas,
    ) {}

    /** La caja abierta; `data` es null si está cerrada. */
    public function actual(Request $request): JsonResponse
    {
        $estado = $this->cajas->actual($request->user());

        return response()->json(['data' => $estado ? new CajaResource($estado) : null]);
    }

    public function abrir(AbrirCajaRequest $request): JsonResponse
    {
        $estado = $this->cajas->abrir($request->user(), $request->validated());

        return (new CajaResource($estado))->response()->setStatusCode(201);
    }

    public function mover(MovimientoCajaRequest $request): JsonResponse
    {
        $estado = $this->cajas->mover($request->user(), $request->validated());

        return (new CajaResource($estado))->response()->setStatusCode(200);
    }

    public function anularMovimiento(Request $request, CajaMovimiento $movimiento): CajaResource
    {
        return new CajaResource($this->cajas->anularMovimiento($request->user(), $movimiento));
    }

    public function cerrar(CerrarCajaRequest $request): JsonResponse
    {
        $estado = $this->cajas->cerrar($request->user(), $request->validated());

        return (new CajaResource($estado))->response()->setStatusCode(200);
    }

    public function index(Request $request): AnonymousResourceCollection
    {
        $datos = $request->validate(['por_pagina' => ['nullable', 'integer', 'min:1', 'max:100']]);

        return CajaCerradaResource::collection($this->cajas->historial((int) ($datos['por_pagina'] ?? 20)));
    }

    public function show(Caja $caja): CajaResource
    {
        return new CajaResource($this->cajas->estado($caja));
    }
}
