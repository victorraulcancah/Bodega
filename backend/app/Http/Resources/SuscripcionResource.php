<?php

namespace App\Http\Resources;

use App\Models\Suscripcion;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Suscripcion */
class SuscripcionResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'fecha_inicio' => $this->fecha_inicio->toDateString(),
            'fecha_fin' => $this->fecha_fin->toDateString(),
            'monto' => (float) $this->monto,
            'observacion' => $this->observacion,
            'registrada_el' => $this->created_at?->toIso8601String(),
        ];
    }
}
