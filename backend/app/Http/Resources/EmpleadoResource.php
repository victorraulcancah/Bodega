<?php

namespace App\Http\Resources;

use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin User */
class EmpleadoResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'email' => $this->email,
            'es_dueno' => $this->esDueno(),
            'rol_id' => $this->rol_id,
            'rol_nombre' => $this->nombreDelRol(),
            'activo' => $this->activo,
        ];
    }
}
