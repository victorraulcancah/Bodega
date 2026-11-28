<?php

namespace App\Http\Requests\Acceso;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Support\Str;
use Illuminate\Validation\Rules\Password;

/** Crear (POST) o cambiar (PUT) un usuario de la bodega. */
class GuardarEmpleadoRequest extends FormRequest
{
    protected function prepareForValidation(): void
    {
        if (is_string($this->input('email'))) {
            $this->merge(['email' => Str::lower(trim($this->input('email')))]);
        }
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        if ($this->isMethod('post')) {
            return [
                'name' => ['required', 'string', 'max:255'],
                'email' => ['required', 'string', 'email', 'max:255', 'unique:users,email'],
                'password' => ['required', 'string', Password::min(8)],
                'rol_id' => ['required', 'integer'],
            ];
        }

        return [
            'name' => ['sometimes', 'required', 'string', 'max:255'],
            'rol_id' => ['sometimes', 'required', 'integer'],
            'activo' => ['sometimes', 'required', 'boolean'],
            'password' => ['nullable', 'string', Password::min(8)],
        ];
    }
}
