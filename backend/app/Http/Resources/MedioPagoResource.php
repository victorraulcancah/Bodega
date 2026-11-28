<?php

namespace App\Http\Resources;

use App\Models\MedioPago;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin MedioPago */
class MedioPagoResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'nombre' => $this->nombre,
            'tipo' => $this->tipo->value,
            'detalle' => $this->detalle,
            'activo' => $this->activo,
        ];
    }
}
