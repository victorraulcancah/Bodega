<?php

namespace App\Http\Resources;

use App\Models\RolBodega;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin RolBodega */
class RolResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'nombre' => $this->nombre,
            'permisos' => $this->permisos,
            'usuarios' => (int) ($this->usuarios_count ?? 0),
        ];
    }
}
