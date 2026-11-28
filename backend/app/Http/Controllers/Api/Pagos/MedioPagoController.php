<?php

namespace App\Http\Controllers\Api\Pagos;

use App\Http\Controllers\Controller;
use App\Http\Requests\Pagos\GuardarMedioPagoRequest;
use App\Http\Resources\MedioPagoResource;
use App\Models\MedioPago;
use App\Services\Interfaces\MedioPagoServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;

class MedioPagoController extends Controller
{
    public function __construct(
        private readonly MedioPagoServiceInterface $medios,
    ) {}

    /** Los activos; con `todos=1`, también los apagados (para administrarlos). */
    public function index(Request $request): AnonymousResourceCollection
    {
        $todos = $request->boolean('todos') && $request->user()->puede('metodos-de-pago.ver');

        return MedioPagoResource::collection($this->medios->listar($request->user(), ! $todos));
    }

    public function store(GuardarMedioPagoRequest $request): JsonResponse
    {
        $medio = $this->medios->crear($request->user(), $request->validated());

        return (new MedioPagoResource($medio))->response()->setStatusCode(201);
    }

    public function update(GuardarMedioPagoRequest $request, MedioPago $medio): MedioPagoResource
    {
        return new MedioPagoResource($this->medios->actualizar($medio, $request->validated()));
    }

    public function destroy(MedioPago $medio): Response
    {
        $this->medios->eliminar($medio);

        return response()->noContent();
    }
}
