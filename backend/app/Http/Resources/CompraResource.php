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
            // null: al crédito o sin anotar con qué.
            'pago' => $this->medio_pago_nombre === null ? null : [
                'medio' => $this->medio_pago_nombre,
                'de_caja' => $this->caja_movimiento_id !== null,
            ],
            // Lo que falta que llegue; null: ya está en el almacén.
            'por_recibir' => $this->por_recibir === null ? null : array_map(fn (array $l) => [
                'producto' => $l['producto'],
                'presentacion' => $l['presentacion'],
                'cantidad' => $l['cantidad'],
                'importe' => $l['costo_total'],
            ], $this->por_recibir),
            'anulada' => $this->anulada_el === null ? null : [
                'fecha' => $this->anulada_el->format('Y-m-d H:i:s'),
                'motivo' => $this->motivo_anulacion,
                'por' => $this->relationLoaded('anuladaPor') ? $this->anuladaPor?->name : null,
            ],            'lineas' => MovimientoResource::collection($this->whenLoaded('lineas')),
        ];
    }
}
