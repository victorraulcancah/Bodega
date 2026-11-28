<?php

namespace App\Http\Requests\Acceso;

use App\Support\Permisos;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class GuardarRolRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'nombre' => ['required', 'string', 'max:60'],
            'permisos' => ['required', 'array', 'min:1'],
            'permisos.*' => ['string', Rule::in(Permisos::todos())],
        ];
    }

    /** @return array<string, string> */
    public function messages(): array
    {
        return [
            'permisos.required' => 'Marca al menos un permiso.',
            'permisos.min' => 'Marca al menos un permiso.',
        ];
    }
}
