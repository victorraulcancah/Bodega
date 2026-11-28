<?php

namespace App\Http\Resources;

use App\Models\Clasificacion;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Clasificacion */
class ClasificacionResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'tipo' => $this->tipo->value,
            'padre_id' => $this->padre_id,
            'nombre' => $this->nombre,
            'hijas' => self::collection($this->whenLoaded('hijas')),
        ];
    }
}
