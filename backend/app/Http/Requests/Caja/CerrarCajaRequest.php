<?php

namespace App\Http\Requests\Caja;

use Illuminate\Foundation\Http\FormRequest;

class CerrarCajaRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'caja_id' => ['required', 'integer'],
            'monto_contado' => ['required', 'numeric', 'min:0', 'max:9999999'],
            'observacion' => ['nullable', 'string', 'max:255'],
        ];
    }
}
