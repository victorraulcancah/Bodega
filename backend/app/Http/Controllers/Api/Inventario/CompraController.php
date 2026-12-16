<?php

namespace App\Http\Controllers\Api\Inventario;

use App\Http\Controllers\Controller;
use App\Http\Requests\AnularRequest;
use App\Http\Requests\Inventario\DevolverCompraRequest;
use App\Http\Requests\Inventario\FinalizarCompraRequest;
use App\Http\Requests\Inventario\RecibirCompraRequest;
use App\Http\Requests\Inventario\ReembolsoCompraRequest;
use App\Http\Requests\Inventario\StoreCompraRequest;
use App\Http\Resources\CompraResource;
use App\Http\Resources\CotizacionLineaResource;
use App\Models\Compra;
use App\Services\Interfaces\CompraServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class CompraController extends Controller
{
    public function __construct(
        private readonly CompraServiceInterface $compras,
    ) {}

    public function index(Request $request): AnonymousResourceCollection
    {
        $filtros = $request->validate([
            'desde' => ['nullable', 'date_format:Y-m-d'],
            'hasta' => ['nullable', 'date_format:Y-m-d'],
            'por_recibir' => ['nullable', 'boolean'],
            'por_pagina' => ['nullable', 'integer', 'min:1', 'max:100'],
        ]);

        return CompraResource::collection(
            $this->compras->listar($filtros, (int) ($filtros['por_pagina'] ?? 20)),
        );
    }

    public function show(Compra $compra): CompraResource
    {
        return new CompraResource($this->compras->detalle($compra));
    }

    public function cotizar(StoreCompraRequest $request): JsonResponse
    {
        $cotizacion = $this->compras->cotizar($request->validated());

        return response()->json(['data' => [
            'total' => $cotizacion['total'],
            'lineas' => CotizacionLineaResource::collection($cotizacion['lineas']),
        ]]);
    }

    public function anular(AnularRequest $request, Compra $compra): CompraResource
    {
        return new CompraResource(
            $this->compras->anular($request->user(), $compra, $request->validated('motivo')),
        );
    }

    public function recibir(RecibirCompraRequest $request, Compra $compra): CompraResource
    {
        return new CompraResource($this->compras->recibir($request->user(), $compra, $request->validated()));
    }

    public function finalizar(FinalizarCompraRequest $request, Compra $compra): CompraResource
    {
        return new CompraResource($this->compras->finalizar($request->user(), $compra, $request->validated()));
    }

    public function devolver(DevolverCompraRequest $request, Compra $compra): CompraResource
    {
        return new CompraResource($this->compras->devolver($request->user(), $compra, $request->validated()));
    }

    public function reembolso(ReembolsoCompraRequest $request, Compra $compra): CompraResource
    {
        return new CompraResource($this->compras->reembolso($request->user(), $compra, $request->validated()));
    }

    /** 201 si se registró; 200 si la referencia ya existía. */
    public function store(StoreCompraRequest $request): JsonResponse
    {
        $compra = $this->compras->registrar($request->user(), $request->validated());

        return (new CompraResource($compra))
            ->response()
            ->setStatusCode($compra->wasRecentlyCreated ? 201 : 200);
    }
}
