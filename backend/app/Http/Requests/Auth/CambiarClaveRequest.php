<?php

namespace App\Http\Requests\Auth;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rules\Password;

class CambiarClaveRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            // Aunque alguien tenga el teléfono abierto, necesita la actual.
            'actual' => ['required', 'string', 'current_password:api'],
            'password' => ['required', 'string', 'different:actual', Password::min(8)],
        ];
    }

    /** @return array<string, string> */
    public function messages(): array
    {
        return [
            'actual.current_password' => 'La contraseña actual no es correcta.',
            'password.different' => 'La contraseña nueva debe ser distinta.',
            'password.min' => 'La contraseña nueva debe tener al menos :min caracteres.',
        ];
    }
}
