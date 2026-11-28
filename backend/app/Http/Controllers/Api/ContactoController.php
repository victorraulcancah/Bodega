<?php

namespace App\Http\Controllers\Api;

use App\Enums\TipoContacto;
use App\Http\Controllers\Controller;
use App\Http\Requests\ContactoRequest;
use App\Http\Resources\ContactoResource;
use App\Models\Contacto;
use App\Services\Interfaces\ContactoServiceInterface;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Http\Response;

/** Clientes y proveedores: la ruta dice de cuál se trata. */
class ContactoController extends Controller
{
    public function __construct(
        private readonly ContactoServiceInterface $contactos,
    ) {}

    public function index(Request $request): AnonymousResourceCollection
    {
        $filtros = $request->validate([
            'buscar' => ['nullable', 'string', 'max:100'],
            'por_pagina' => ['nullable', 'integer', 'min:1', 'max:200'],
        ]);

        return ContactoResource::collection($this->contactos->listar(
            $this->tipo($request),
            $filtros,
            (int) ($filtros['por_pagina'] ?? 100),
        ));
    }

    public function store(ContactoRequest $request): JsonResponse
    {
        $contacto = $this->contactos->crear($request->user(), $this->tipo($request), $request->validated());

        return (new ContactoResource($contacto))->response()->setStatusCode(201);
    }

    public function update(ContactoRequest $request, Contacto $contacto): ContactoResource
    {
        $this->exigirTipo($request, $contacto);

        return new ContactoResource($this->contactos->actualizar($contacto, $request->validated()));
    }

    public function destroy(Request $request, Contacto $contacto): Response
    {
        $this->exigirTipo($request, $contacto);
        $this->contactos->eliminar($contacto);

        return response()->noContent();
    }

    private function tipo(Request $request): TipoContacto
    {
        return TipoContacto::from($request->route('tipo'));
    }

    /** Por la ruta de clientes no se toca a un proveedor. */
    private function exigirTipo(Request $request, Contacto $contacto): void
    {
        abort_unless($contacto->tipo === $this->tipo($request), 404);
    }
}
