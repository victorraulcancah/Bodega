<?php

namespace App\Http\Requests\Inventario;

use Illuminate\Foundation\Http\FormRequest;

/** Sirve para registrar una compra y para cotizarla. */
class StoreCompraRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'referencia_externa' => ['nullable', 'string', 'max:64'],
            'lineas' => ['required', 'array', 'min:1', 'max:200'],
            'lineas.*.presentacion_id' => ['required', 'integer'],
            'lineas.*.cantidad' => ['required', 'numeric', 'gt:0', 'max:999999'],
            // Lo que costó cada uno, o lo pagado por toda la línea.
            'lineas.*.costo_unitario' => ['required_without:lineas.*.costo_total', 'numeric', 'gt:0', 'max:999999'],
            'lineas.*.costo_total' => ['nullable', 'numeric', 'gt:0', 'max:9999999'],
        ];
    }
}
