<?php

namespace App\Http\Controllers\Api\Admin;

use App\Enums\EstadoEmpresa;
use App\Http\Controllers\Controller;
use App\Http\Requests\Empresa\CambiarEstadoEmpresaRequest;
use App\Http\Requests\Empresa\StoreEmpresaRequest;
use App\Http\Requests\Empresa\UpdateEmpresaRequest;
use App\Http\Resources\EmpresaResource;
use App\Models\Empresa;
use App\Services\Interfaces\EmpresaServiceInterface;
use App\Services\Interfaces\PlanServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class EmpresaController extends Controller
{
    public function __construct(
        private readonly EmpresaServiceInterface $empresas,
    ) {}

    public function index(Request $request): AnonymousResourceCollection
    {
        $filtros = $request->validate([
            'buscar' => ['nullable', 'string', 'max:100'],
            'situacion' => ['nullable', 'in:vigente,por_vencer,vencida,suspendida'],
            'por_pagina' => ['nullable', 'integer', 'min:1', 'max:100'],
        ]);

        return EmpresaResource::collection(
            $this->empresas->listar($filtros, (int) ($filtros['por_pagina'] ?? 15)),
        );
    }

    public function resumen(): JsonResponse
    {
        return response()->json(['data' => $this->empresas->resumen()]);
    }

    public function store(StoreEmpresaRequest $request): JsonResponse
    {
        $empresa = $this->empresas->registrar($request->validated());

        return (new EmpresaResource($empresa))->response()->setStatusCode(201);
    }

    public function show(Empresa $empresa, PlanServiceInterface $planes): EmpresaResource
    {
        $detalle = $this->empresas->detalle($empresa);
        $detalle->setAttribute('uso_plan', $planes->resumen($detalle));

        return new EmpresaResource($detalle);
    }

    public function update(UpdateEmpresaRequest $request, Empresa $empresa): EmpresaResource
    {
        return new EmpresaResource($this->empresas->actualizar($empresa, $request->validated()));
    }

    public function cambiarEstado(CambiarEstadoEmpresaRequest $request, Empresa $empresa): EmpresaResource
    {
        $estado = EstadoEmpresa::from($request->validated('estado'));

        return new EmpresaResource($this->empresas->cambiarEstado($empresa, $estado));
    }
}
