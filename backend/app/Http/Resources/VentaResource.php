<?php

namespace App\Http\Resources;

use App\Models\Comprobante;
use App\Models\Venta;
use App\Models\VentaCambio;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Venta */
class VentaResource extends JsonResource
{
    /** @return array<string, mixed> */
    private function resumenDe(Comprobante $comprobante): array
    {
        return [
            'id' => $comprobante->id,
            'tipo' => $comprobante->tipo_doc->clave(),
            'numero_completo' => $comprobante->numeroCompleto(),
            'estado' => $comprobante->estado->value,
            'mensaje' => $comprobante->sunat_mensaje,
        ];
    }

    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'numero' => $this->numero,
            'numero_completo' => $this->numeroCompleto(),
            'fecha' => $this->fecha->format('Y-m-d H:i:s'),
            'medio_pago' => [
                'id' => $this->medio_pago_id,
                'nombre' => $this->medio_pago_nombre,
                'tipo' => $this->medio_pago_tipo->value,
            ],
            'recibido' => $this->recibido,
            'vuelto' => $this->vuelto,
            'cliente' => $this->cliente,
            'cliente_id' => $this->cliente_id,
            // Lo cobrado de lo fiado.
            'pagado' => $this->whenLoaded('abonos', fn () => round($this->abonos->sum('monto'), 2)),
            'anulada' => $this->anulada_el === null ? null : [
                'fecha' => $this->anulada_el->format('Y-m-d H:i:s'),
                'motivo' => $this->motivo_anulacion,
                'por' => $this->relationLoaded('anuladaPor') ? $this->anuladaPor?->name : null,
            ],
            // Las veces que se corrigió y cómo estaba antes de cada una.
            'cambios' => $this->whenLoaded('cambios', fn () => $this->cambios->map(fn (VentaCambio $c) => [
                'fecha' => $c->fecha->format('Y-m-d H:i:s'),
                'por' => $c->relationLoaded('usuario') ? $c->usuario?->name : null,
                'total_anterior' => (float) $c->antes['total'],
                'medio_anterior' => $c->antes['medio_pago'],
            ])->all()),
            'total' => $this->total,
            // Cuánto se rebajó (y cuánto se regaló) respecto a los precios de lista.
            ...$this->whenLoaded('lineas', fn () => [
                'descuento' => round($this->lineas->where('regalo', false)->sum('descuento'), 2),
                'regalos' => round($this->lineas->where('regalo', true)->sum('descuento'), 2),
                'subtotal' => round($this->total + $this->lineas->where('regalo', false)->sum('descuento'), 2),
            ]),
            'ganancia' => $request->user()->puede('ganancias.ver') ? $this->ganancia : null,
            'lineas' => MovimientoResource::collection($this->whenLoaded('lineas')),
            // null: se quedó como nota de venta.
            'comprobante' => $this->whenLoaded('comprobantes', function () {
                $vigente = $this->comprobantes->last();

                if ($vigente === null) {
                    return null;
                }

                $nota = $vigente->relationLoaded('notasCredito') ? $vigente->notasCredito->last() : null;

                return [
                    ...$this->resumenDe($vigente),
                    'nota_credito' => $nota ? $this->resumenDe($nota) : null,
                ];
            }),
        ];
    }
}
