<?php

namespace App\Http\Resources;

use App\Models\Caja;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** Lo justo para el historial. @mixin Caja */
class CajaCerradaResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'abierta_el' => $this->abierta_el->format('Y-m-d H:i:s'),
            'cerrada_el' => $this->cerrada_el?->format('Y-m-d H:i:s'),
            'cerrada_por' => $this->cerradaPor?->name,
            'esperado' => $this->monto_esperado,
            'monto_contado' => $this->monto_contado,
            'diferencia' => $this->diferencia,
        ];
    }
}
