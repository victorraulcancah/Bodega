<?php

namespace App\Http\Requests\Ventas;

class EditarVentaRequest extends CotizarCorreccionRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            ...parent::rules(),
            'referencia_externa' => ['nullable', 'string', 'max:64'],
            'medio_pago_id' => ['required', 'integer'],
            'recibido' => ['nullable', 'numeric', 'min:0', 'max:9999999'],
            'cliente' => ['nullable', 'string', 'max:150'],
            'cliente_id' => ['nullable', 'integer'],
            // Para ventas de otro turno: si la diferencia en efectivo se mueve ahora.
            'mover_caja' => ['nullable', 'boolean'],
        ];
    }
}
