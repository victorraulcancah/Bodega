<?php

namespace App\Http\Requests\Pagos;

use App\Enums\TipoPago;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

/** Crear (POST) o cambiar (PUT) un medio de pago. */
class GuardarMedioPagoRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        if ($this->isMethod('post')) {
            return [
                'nombre' => ['required', 'string', 'max:60'],
                'tipo' => ['required', Rule::enum(TipoPago::class)],
                'detalle' => ['nullable', 'string', 'max:150'],
            ];
        }

        return [
            'nombre' => ['sometimes', 'required', 'string', 'max:60'],
            'detalle' => ['nullable', 'string', 'max:150'],
            'activo' => ['sometimes', 'required', 'boolean'],
        ];
    }
}
