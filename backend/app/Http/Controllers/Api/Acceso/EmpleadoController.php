<?php

namespace App\Http\Controllers\Api\Acceso;

use App\Http\Controllers\Controller;
use App\Http\Requests\Acceso\GuardarEmpleadoRequest;
use App\Http\Resources\EmpleadoResource;
use App\Models\User;
use App\Services\Interfaces\EmpleadoServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class EmpleadoController extends Controller
{
    public function __construct(
        private readonly EmpleadoServiceInterface $empleados,
    ) {}

    public function index(Request $request): AnonymousResourceCollection
    {
        return EmpleadoResource::collection($this->empleados->listar($request->user()));
    }

    public function store(GuardarEmpleadoRequest $request): JsonResponse
    {
        $usuario = $this->empleados->crear($request->user(), $request->validated());

        return (new EmpleadoResource($usuario))->response()->setStatusCode(201);
    }

    public function update(GuardarEmpleadoRequest $request, User $usuario): EmpleadoResource
    {
        return new EmpleadoResource(
            $this->empleados->actualizar($request->user(), $usuario, $request->validated()),
        );
    }
}
