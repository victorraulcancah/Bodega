<?php

namespace App\Http\Resources;

use App\Models\Compra;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Compra */
class CompraResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'fecha' => $this->fecha->format('Y-m-d H:i:s'),
            'total' => $this->total,
            'proveedor' => $this->whenLoaded('proveedor', fn () => $this->proveedor?->nombre),
            // null: se pagó al contado.
            'deuda' => $this->whenLoaded('deuda', fn () => $this->deuda === null ? null : [
                'monto' => $this->deuda->monto,
                'pagado' => round($this->deuda->abonos->whereNull('anulado_el')->sum('monto'), 2),
                'vence' => $this->deuda->vence?->toDateString(),
            ]),
            'anulada' => $this->anulada_el === null ? null : [
                'fecha' => $this->anulada_el->format('Y-m-d H:i:s'),
                'motivo' => $this->motivo_anulacion,
                'por' => $this->relationLoaded('anuladaPor') ? $this->anuladaPor?->name : null,
            ],            'lineas' => MovimientoResource::collection($this->whenLoaded('lineas')),
        ];
    }
}
