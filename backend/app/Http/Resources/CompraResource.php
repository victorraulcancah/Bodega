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
        $devoluciones = collect($this->devoluciones ?? []);
        $deuda = $this->deuda;
        $abonado = $deuda === null ? 0 : round($deuda->abonos->whereNull('anulado_el')->sum('monto'), 2);
        // Lo que se pagó al comprar: lo que costaba entonces menos lo que se quedó debiendo.
        $alComprar = $this->total + $devoluciones->sum('valor')
            - ($deuda === null ? 0 : $deuda->monto + $devoluciones->sum('de_deuda'));

        return [
            'id' => $this->id,
            'fecha' => $this->fecha->format('Y-m-d H:i:s'),
            'total' => $this->total,
            'estado' => $this->estado(),
            'proveedor' => $this->whenLoaded('proveedor', fn () => $this->proveedor?->nombre),
            // null: se pagó al contado, o ya no se debe nada porque no llegó o se devolvió.
            'deuda' => $this->whenLoaded('deuda', fn () => $deuda === null || ($deuda->anulada_el !== null && $this->anulada_el === null) ? null : [
                'monto' => $deuda->monto,
                'pagado' => $abonado,
                'vence' => $deuda->vence?->toDateString(),
            ]),
            'dinero' => [
                'pagado' => round($alComprar + $abonado, 2),
                'debe' => $deuda === null || $deuda->anulada_el !== null ? 0 : round($deuda->monto - $abonado, 2),
                'por_devolverte' => round($devoluciones->whereNull('reembolso')->sum('por_cobrar'), 2),
                'devuelto' => round($devoluciones->whereNotNull('reembolso')->sum('por_cobrar'), 2),
            ],
            // null: al crédito o sin anotar con qué.
            'pago' => $this->medio_pago_nombre === null ? null : [
                'medio' => $this->medio_pago_nombre,
                'de_caja' => $this->caja_movimiento_id !== null,
                'detalle' => array_map(fn (array $p) => [
                    'medio' => $p['nombre'],
                    'monto' => $p['monto'],
                ], $this->pagos ?? []),
            ],
            // Lo que falta que llegue; null: no se espera nada más.
            'por_recibir' => $this->por_recibir === null ? null : collect($this->por_recibir)
                ->map(fn (array $l, int $i) => [
                    'indice' => $i,
                    'producto' => $l['producto'],
                    'presentacion' => $l['presentacion'],
                    'pedido' => $l['pedido'] ?? $l['cantidad'],
                    'cantidad' => $l['cantidad'],
                    'importe' => $l['costo_total'],
                ])
                ->filter(fn (array $l) => $l['cantidad'] > 0)
                ->values()->all(),
            'no_llego' => $this->no_llego ?? [],
            // Lo que llegó y todavía se le podría devolver al proveedor.
            'devolvible' => $this->whenLoaded('lineas', fn () => $this->anulada_el !== null ? [] : $this->lineas
                ->map(function ($linea) use ($devoluciones) {
                    $devuelto = $devoluciones->flatMap(fn (array $d) => $d['lineas'] ?? [])
                        ->where('linea_id', $linea->id)->sum('cantidad');

                    return [
                        'linea_id' => $linea->id,
                        'producto' => $linea->producto_nombre,
                        'presentacion' => $linea->presentacion_nombre,
                        'cantidad' => round($linea->cantidad - $devuelto, 3),
                        'importe' => round($linea->importe * ($linea->cantidad - $devuelto) / $linea->cantidad, 2),
                    ];
                })
                ->filter(fn (array $l) => $l['cantidad'] > 0)
                ->values()->all()),
            'anulada' => $this->anulada_el === null ? null : [
                'fecha' => $this->anulada_el->format('Y-m-d H:i:s'),
                'motivo' => $this->motivo_anulacion,
                'por' => $this->relationLoaded('anuladaPor') ? $this->anuladaPor?->name : null,
            ],            'lineas' => MovimientoResource::collection($this->whenLoaded('lineas')),
        ];
    }

    private function estado(): string
    {
        return match (true) {
            $this->anulada_el !== null => 'anulada',
            $this->por_recibir !== null => empty($this->recepciones) ? 'por_recibir' : 'parcial',
            ! empty($this->no_llego) => 'incompleta',
            default => 'recibida',
        };
    }
}
