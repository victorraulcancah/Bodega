<?php

namespace App\Http\Requests\Inventario;

use Illuminate\Foundation\Http\FormRequest;

class FinalizarCompraRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'motivo' => ['required', 'string', 'max:150'],
            // Sin reembolso: lo ya pagado queda por cobrarle al proveedor.
            'reembolso' => ['nullable', 'array'],
            'reembolso.medio_pago_id' => ['required_with:reembolso', 'integer'],
            'reembolso.a_caja' => ['nullable', 'boolean'],
        ];
    }
}
