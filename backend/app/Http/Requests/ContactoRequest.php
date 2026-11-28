<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

/** Un cliente o proveedor. */
class ContactoRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'nombre' => ['required', 'string', 'max:150'],
            'documento' => ['nullable', 'string', 'max:15', 'alpha_num'],
            'telefono' => ['nullable', 'string', 'max:20'],
            'direccion' => ['nullable', 'string', 'max:255'],
        ];
    }
}
