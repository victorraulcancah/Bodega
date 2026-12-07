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
            'presentacion_id' => $this->presentacion_id,
            'producto' => $this->producto_nombre,
            // Para escribir lo suelto ("250 g") en una nota de venta o compra.
            'unidad_base' => $this->whenLoaded('producto', fn () => $this->producto->unidad_base->value),
            'presentacion' => $this->presentacion_nombre,
            'cantidad' => $this->cantidad,
            'unidades_base' => $this->unidades_base,
            // El importe de una compra o de un ajuste es un costo.
            'importe' => $this->tipo->esDeVenta() || $request->user()->puede('ganancias.ver', 'compras.ver')
                ? $this->importe
                : null,
            'ganancia' => $request->user()->puede('ganancias.ver') ? $this->ganancia : null,
            'stock_resultante' => $this->stock_resultante,
            'suelto' => $this->suelto,
            'motivo' => $this->motivo,
            'descuento' => $this->descuento,
            'regalo' => $this->regalo,
        ];
    }
}
