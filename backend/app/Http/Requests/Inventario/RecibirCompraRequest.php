<?php

namespace App\Http\Requests\Inventario;

use Illuminate\Foundation\Http\FormRequest;

class RecibirCompraRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'referencia_externa' => ['nullable', 'string', 'max:64'],
            // Sin líneas: llegó todo lo que faltaba.
            'lineas' => ['nullable', 'array', 'min:1', 'max:200'],
            'lineas.*.indice' => ['required', 'integer', 'min:0', 'distinct'],
            'lineas.*.cantidad' => ['required', 'numeric', 'gt:0', 'max:999999'],
        ];
    }
}
