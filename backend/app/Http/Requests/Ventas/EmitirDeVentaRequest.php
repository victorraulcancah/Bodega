<?php

namespace App\Http\Requests\Ventas;

use Illuminate\Foundation\Http\FormRequest;

/** Boleta o factura para una venta ya cobrada. */
class EmitirDeVentaRequest extends FormRequest
{
    use ReglasComprobanteVenta;

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return $this->reglasComprobante('required');
    }
}
