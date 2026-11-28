<?php

namespace App\Http\Resources;

use App\Services\Inventario\ResultadoLinea;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** Lo que pasaría con una línea, antes de confirmarla. @mixin ResultadoLinea */
class CotizacionLineaResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'producto_id' => $this->resource->producto->id,
            'producto' => $this->resource->producto->nombre,
            'presentacion' => $this->resource->presentacion,
            'cantidad' => $this->resource->cantidad,
            'unidades_base' => $this->resource->unidadesBase,
            'importe' => $this->resource->importe,
            'ganancia' => $this->resource->ganancia,
            'stock_resultante' => $this->resource->stockResultante,
            'costo_promedio' => $this->resource->costoPromedio,
            'suelto' => $this->resource->suelto,
            'regla' => $this->resource->regla,
        ];
    }
}
