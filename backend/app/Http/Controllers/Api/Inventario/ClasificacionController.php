<?php

namespace App\Http\Controllers\Api\Inventario;

use App\Enums\TipoClasificacion;
use App\Http\Controllers\Controller;
use App\Http\Requests\Inventario\StoreClasificacionRequest;
use App\Http\Resources\ClasificacionResource;
use App\Services\Interfaces\CatalogoServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Validation\Rule;

class ClasificacionController extends Controller
{
    public function __construct(
        private readonly CatalogoServiceInterface $catalogo,
    ) {}

    public function index(Request $request): AnonymousResourceCollection
    {
        $datos = $request->validate(['tipo' => ['required', Rule::enum(TipoClasificacion::class)]]);

        return ClasificacionResource::collection(
            $this->catalogo->clasificaciones(TipoClasificacion::from($datos['tipo'])),
        );
    }

    /** 201 si se creó; 200 si ya existía. */
    public function store(StoreClasificacionRequest $request): JsonResponse
    {
        $clasificacion = $this->catalogo->crearClasificacion($request->user(), $request->validated());

        return (new ClasificacionResource($clasificacion))
            ->response()
            ->setStatusCode($clasificacion->wasRecentlyCreated ? 201 : 200);
    }
}
