<?php

namespace App\Http\Resources;

use App\Models\Movimiento;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Movimiento */
class MovimientoResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'tipo' => $this->tipo->value,
            'fecha' => $this->fecha->format('Y-m-d H:i:s'),
            'producto_id' => $this->producto_id,
            'producto' => $this->producto_nombre,
            'presentacion' => $this->presentacion_nombre,
            'cantidad' => $this->cantidad,
            'unidades_base' => $this->unidades_base,
            'importe' => $this->importe,
            'ganancia' => $this->ganancia,
            'stock_resultante' => $this->stock_resultante,
            'suelto' => $this->suelto,
        ];
    }
}
