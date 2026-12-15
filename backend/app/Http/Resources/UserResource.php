<?php

namespace App\Http\Resources;

use App\Models\User;
use App\Support\Planes;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin User */
class UserResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'email' => $this->email,
            'rol' => $this->rol->value,
            'rol_nombre' => $this->nombreDelRol(),
            // Las pantallas y acciones que la app debe mostrarle.
            'permisos' => $this->permisos(),
            // Las funciones extra del plan de su bodega (credito, compras): la app esconde lo que no trae.
            'funciones' => $this->empresa_id === null ? [] : Planes::de($this->empresa)['funciones'],
            'empresa' => $this->whenLoaded('empresa', fn () => $this->empresa
                ? new EmpresaResource($this->empresa)
                : null),
        ];
    }
}
