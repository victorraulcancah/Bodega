<?php

namespace App\Http\Controllers\Api\Inventario;

use App\Http\Controllers\Controller;
use App\Http\Requests\Inventario\AsignarCodigoRequest;
use App\Http\Requests\Inventario\StoreProductoRequest;
use App\Http\Resources\MovimientoResource;
use App\Http\Resources\ProductoResource;
use App\Models\Presentacion;
use App\Models\Producto;
use App\Services\Interfaces\CatalogoServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class ProductoController extends Controller
{
    public function __construct(
        private readonly CatalogoServiceInterface $catalogo,
    ) {}

    public function index(Request $request): AnonymousResourceCollection
    {
        $filtros = $request->validate([
            'buscar' => ['nullable', 'string', 'max:100'],
            'por_pagina' => ['nullable', 'integer', 'min:1', 'max:200'],
        ]);

        return ProductoResource::collection(
            $this->catalogo->listar($filtros, (int) ($filtros['por_pagina'] ?? 50)),
        );
    }

    public function show(Producto $producto): ProductoResource
    {
        return new ProductoResource($this->catalogo->detalle($producto));
    }

    public function store(StoreProductoRequest $request): JsonResponse
    {
        $producto = $this->catalogo->crearProducto($request->user(), $request->validated());

        return (new ProductoResource($producto))->response()->setStatusCode(201);
    }

    /** El producto del código leído y cuál de sus presentaciones es. */
    public function porCodigo(string $codigo): JsonResponse
    {
        $presentacion = $this->catalogo->porCodigo($codigo);

        abort_if($presentacion === null, 404, 'El código no está registrado.');

        return (new ProductoResource($this->catalogo->detalle($presentacion->producto)))
            ->additional(['presentacion_id' => $presentacion->id])
            ->response();
    }

    public function asignarCodigo(AsignarCodigoRequest $request, Presentacion $presentacion): ProductoResource
    {
        return new ProductoResource(
            $this->catalogo->asignarCodigo($presentacion, $request->validated('codigo_barras')),
        );
    }

    /** El kardex del producto, del más reciente al más antiguo. */
    public function movimientos(Request $request, Producto $producto): AnonymousResourceCollection
    {
        $datos = $request->validate(['por_pagina' => ['nullable', 'integer', 'min:1', 'max:200']]);

        return MovimientoResource::collection(
            $this->catalogo->movimientos($producto, (int) ($datos['por_pagina'] ?? 50)),
        );
    }
}
