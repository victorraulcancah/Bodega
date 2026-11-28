<?php

namespace App\Http\Controllers\Api\Acceso;

use App\Http\Controllers\Controller;
use App\Http\Requests\Acceso\GuardarRolRequest;
use App\Http\Resources\RolResource;
use App\Models\RolBodega;
use App\Services\Interfaces\RolServiceInterface;
use App\Support\Permisos;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;

class RolController extends Controller
{
    public function __construct(
        private readonly RolServiceInterface $roles,
    ) {}

    /** Las pantallas y acciones que se pueden repartir. */
    public function permisos(): JsonResponse
    {
        return response()->json(['data' => Permisos::catalogo()]);
    }

    public function index(): AnonymousResourceCollection
    {
        return RolResource::collection($this->roles->listar());
    }

    public function store(GuardarRolRequest $request): JsonResponse
    {
        $rol = $this->roles->crear($request->user(), $request->validated());

        return (new RolResource($rol))->response()->setStatusCode(201);
    }

    public function update(GuardarRolRequest $request, RolBodega $rol): RolResource
    {
        return new RolResource($this->roles->actualizar($rol, $request->validated()));
    }

    public function destroy(RolBodega $rol): Response
    {
        $this->roles->eliminar($rol);

        return response()->noContent();
    }
}
