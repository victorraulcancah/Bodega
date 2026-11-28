<?php

namespace App\Http\Requests\Caja;

use Illuminate\Foundation\Http\FormRequest;

class AbrirCajaRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'monto_apertura' => ['required', 'numeric', 'min:0', 'max:9999999'],
        ];
    }
}
