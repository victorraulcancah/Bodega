<?php

namespace App\Http\Requests\Ventas;

class StoreVentaRequest extends CotizarVentaRequest
{
    use ReglasComprobanteVenta;

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            ...parent::rules(),
            'referencia_externa' => ['nullable', 'string', 'max:64'],
            'medio_pago_id' => ['required', 'integer'],
            // El servicio exige lo que toque según el tipo de medio.
            'recibido' => ['nullable', 'numeric', 'min:0', 'max:9999999'],
            'cliente' => ['nullable', 'string', 'max:150'],
            // Uno ya registrado; tiene prioridad sobre el nombre.
            'cliente_id' => ['nullable', 'integer'],
            // Sin esto queda como nota de venta.
            ...$this->reglasComprobante('nullable'),
        ];
    }
}
