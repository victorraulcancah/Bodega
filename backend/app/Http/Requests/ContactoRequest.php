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
            'documento' => ['nullable', 'digits_between:8,11'],
            'telefono' => ['nullable', 'string', 'max:20', 'regex:/^[0-9 +()-]+$/'],
            'direccion' => ['nullable', 'string', 'max:255'],
        ];
    }
}
