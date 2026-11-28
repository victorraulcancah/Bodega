<?php

namespace App\Http\Resources;

use App\Models\Comprobante;
use App\Models\ComprobanteDetalle;
use App\Services\Facturacion\DatosQr;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Comprobante */
class ComprobanteResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        $ruta = "/api/comprobantes/{$this->id}";

        return [
            'id' => $this->id,
            // La venta que respalda; las notas no tienen.
            'venta_id' => $this->venta_id,
            'tipo' => $this->tipo_doc->clave(),
            'tipo_doc' => $this->tipo_doc->value,
            'serie' => $this->serie,
            'numero' => $this->numero,
            'numero_completo' => $this->numeroCompleto(),
            'entorno' => $this->entorno->value,
            'fecha_emision' => $this->fecha_emision->format('Y-m-d H:i:s'),
            'moneda' => $this->moneda,
            'cliente' => [
                'tipo_doc' => $this->cliente_tipo_doc,
                'num_doc' => $this->cliente_num_doc,
                'nombre' => $this->cliente_nombre,
                'direccion' => $this->cliente_direccion,
            ],
            'totales' => [
                'gravadas' => $this->op_gravadas,
                'exoneradas' => $this->op_exoneradas,
                'inafectas' => $this->op_inafectas,
                'gratuitas' => $this->op_gratuitas,
                'igv' => $this->igv,
                'total' => $this->total,
            ],
            'forma_pago' => $this->forma_pago,
            'cuotas' => $this->cuotas,
            'afectado' => $this->whenLoaded('afectado', fn () => $this->afectado ? [
                'id' => $this->afectado->id,
                'numero_completo' => $this->afectado->numeroCompleto(),
                'motivo_codigo' => $this->motivo_codigo,
                'motivo_descripcion' => $this->motivo_descripcion,
            ] : null),
            'detalles' => $this->whenLoaded('detalles', fn () => $this->detalles->map(fn (ComprobanteDetalle $d) => [
                'codigo' => $d->codigo,
                'descripcion' => $d->descripcion,
                'unidad' => $d->unidad,
                'cantidad' => $d->cantidad,
                'precio' => $d->precio_unitario,
                'valor_gratuito' => $d->valor_gratuito,
                'afectacion' => $d->afectacion,
                'igv' => $d->igv,
                'total' => $d->total,
            ])),
            'sunat' => [
                'estado' => $this->estado->value,
                'codigo' => $this->sunat_codigo,
                'mensaje' => $this->sunat_mensaje,
                'notas' => $this->sunat_notas ?? [],
                'enviado_el' => $this->enviado_at?->toIso8601String(),
            ],
            // Solo en el detalle: el listado no carga el XML ni el CDR.
            $this->mergeWhen($this->resource->relationLoaded('detalles'), fn () => [
                'hash' => $this->hash,
                'qr' => app(DatosQr::class)->texto($this->resource, $this->empresa->ruc),
                'archivos' => [
                    'ticket' => "{$ruta}/pdf?formato=ticket",
                    'a4' => "{$ruta}/pdf?formato=a4",
                    'xml' => "{$ruta}/xml",
                    'cdr' => $this->cdr ? "{$ruta}/cdr" : null,
                ],
            ]),
        ];
    }
}
