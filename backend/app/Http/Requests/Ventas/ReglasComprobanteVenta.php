<?php

namespace App\Http\Requests\Ventas;

use Illuminate\Validation\Rule;

/** La boleta o factura que se pide para una venta. */
trait ReglasComprobanteVenta
{
    /** @return array<string, array<int, mixed>> */
    protected function reglasComprobante(string $obligatorio): array
    {
        return [
            'comprobante' => [$obligatorio, 'array'],
            'comprobante.tipo' => ['required_with:comprobante', Rule::in(['boleta', 'factura'])],
            'comprobante.cliente' => ['nullable', 'array'],
            'comprobante.cliente.num_doc' => ['nullable', 'string', 'max:15'],
            'comprobante.cliente.nombre' => ['nullable', 'string', 'max:150'],
            'comprobante.cliente.direccion' => ['nullable', 'string', 'max:255'],
            // Cuándo paga lo fiado: SUNAT lo pide en las facturas.
            'comprobante.vence' => ['nullable', 'date_format:Y-m-d', 'after:today'],
        ];
    }
}
