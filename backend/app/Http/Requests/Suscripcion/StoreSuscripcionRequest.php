<?php

namespace App\Http\Requests\Suscripcion;

use Illuminate\Foundation\Http\FormRequest;

class StoreSuscripcionRequest extends FormRequest
{
    /** @return array<string, array<int, string>> */
    public static function reglas(): array
    {
        return [
            'meses' => ['required', 'integer', 'min:1', 'max:36'],
            'monto' => ['required', 'numeric', 'min:0', 'max:99999999'],
            'observacion' => ['nullable', 'string', 'max:255'],
        ];
    }

    /** @return array<string, array<int, string>> */
    public function rules(): array
    {
        return self::reglas();
    }
}
