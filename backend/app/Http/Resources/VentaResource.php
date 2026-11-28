<?php

namespace App\Http\Resources;

use App\Models\Venta;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Venta */
class VentaResource extends JsonResource
{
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
            'total' => $this->total,
            'ganancia' => $request->user()->puede('ganancias.ver') ? $this->ganancia : null,
            'lineas' => MovimientoResource::collection($this->whenLoaded('lineas')),
            // null: se quedó como nota de venta.
            'comprobante' => $this->whenLoaded('comprobantes', function () {
                $vigente = $this->comprobantes->last();

                return $vigente === null ? null : [
                    'id' => $vigente->id,
                    'tipo' => $vigente->tipo_doc->clave(),
                    'numero_completo' => $vigente->numeroCompleto(),
                    'estado' => $vigente->estado->value,
                    'mensaje' => $vigente->sunat_mensaje,
                ];
            }),
        ];
    }
}
