<?php

namespace App\Http\Requests\Inventario;

use Illuminate\Foundation\Http\FormRequest;

class ReembolsoCompraRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'medio_pago_id' => ['required', 'integer'],
            'a_caja' => ['nullable', 'boolean'],
        ];
    }
}
