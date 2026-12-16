<?php

namespace App\Http\Requests\Inventario;

use Illuminate\Foundation\Http\FormRequest;

class DevolverCompraRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'referencia_externa' => ['nullable', 'string', 'max:64'],
            'motivo' => ['required', 'string', 'max:150'],
            'lineas' => ['required', 'array', 'min:1', 'max:200'],
            'lineas.*.linea_id' => ['required', 'integer', 'distinct'],
            'lineas.*.cantidad' => ['required', 'numeric', 'gt:0', 'max:999999'],
            'reembolso' => ['nullable', 'array'],
            'reembolso.medio_pago_id' => ['required_with:reembolso', 'integer'],
            'reembolso.a_caja' => ['nullable', 'boolean'],
        ];
    }
}
