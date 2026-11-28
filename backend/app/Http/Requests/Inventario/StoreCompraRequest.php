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
            'lineas.*.costo_unitario' => ['required', 'numeric', 'gt:0', 'max:999999'],
        ];
    }
}
