<?php

namespace App\Http\Requests\Caja;

use App\Enums\TipoCaja;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class MovimientoCajaRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            // La caja que la app tiene en pantalla.
            'caja_id' => ['required', 'integer'],
            'tipo' => ['required', Rule::enum(TipoCaja::class)],
            'monto' => ['required', 'numeric', 'gt:0', 'max:9999999'],
            'motivo' => ['required', 'string', 'max:150'],
            'referencia_externa' => ['nullable', 'string', 'max:64'],
        ];
    }
}
