<?php

namespace App\Http\Resources;

use App\Models\CajaMovimiento;
use App\Services\Caja\EstadoCaja;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin EstadoCaja */
class CajaResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        $caja = $this->resource->caja;

        return [
            'id' => $caja->id,
            'abierta' => (bool) $caja->abierta,
            'abierta_el' => $caja->abierta_el->format('Y-m-d H:i:s'),
            'abierta_por' => $caja->abiertaPor?->name,
            'cerrada_el' => $caja->cerrada_el?->format('Y-m-d H:i:s'),
            'cerrada_por' => $caja->cerradaPor?->name,
            'monto_apertura' => $caja->monto_apertura,
            'cobros' => $this->resource->cobros,
            'ingresos' => $this->resource->ingresos,
            'egresos' => $this->resource->egresos,
            'esperado' => $this->resource->esperado,
            'monto_contado' => $caja->monto_contado,
            'diferencia' => $caja->diferencia,
            'observacion' => $caja->observacion,
            'movimientos' => $caja->movimientos->map(fn (CajaMovimiento $m) => [
                'id' => $m->id,
                'tipo' => $m->tipo->value,
                'monto' => $m->monto,
                'motivo' => $m->motivo,
                'fecha' => $m->fecha->format('Y-m-d H:i:s'),
                'usuario' => $m->usuario?->name,
                'automatico' => $m->automatico,
                'anulado' => $m->anulado_el !== null,
            ])->values(),
        ];
    }
}
