<?php

namespace App\Services\Facturacion;

use App\Models\Comprobante;

/** Contenido del QR de la representación impresa, según el formato de SUNAT. */
class DatosQr
{
    public function texto(Comprobante $c, string $ruc): string
    {
        return implode('|', [
            $ruc,
            $c->tipo_doc->value,
            $c->serie,
            $c->numero,
            number_format($c->igv, 2, '.', ''),
            number_format($c->total, 2, '.', ''),
            $c->fecha_emision->format('Y-m-d'),
            $c->cliente_tipo_doc,
            $c->cliente_num_doc,
            $c->hash,
        ]);
    }
}
