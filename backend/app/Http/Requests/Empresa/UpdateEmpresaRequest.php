<?php

namespace App\Http\Requests\Empresa;

use App\Models\Empresa;
use App\Support\Planes;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\Validation\Rules\Password;

class UpdateEmpresaRequest extends FormRequest
{
    protected function prepareForValidation(): void
    {
        $dueno = $this->input('dueno');

        if (is_array($dueno) && isset($dueno['email']) && is_string($dueno['email'])) {
            $dueno['email'] = Str::lower(trim($dueno['email']));
        }

        // Sin contraseña nueva, la que tiene se queda.
        if (is_array($dueno) && blank($dueno['password'] ?? null)) {
            unset($dueno['password']);
        }

        if (is_array($dueno)) {
            $this->merge(['dueno' => $dueno]);
        }
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        /** @var Empresa $empresa */
        $empresa = $this->route('empresa');

        return [
            'nombre' => ['required', 'string', 'max:150'],
            'ruc' => ['nullable', 'digits:11', Rule::unique('empresas', 'ruc')->ignore($empresa)],
            'telefono' => ['nullable', 'string', 'max:20', 'regex:/^[0-9 +()-]+$/'],
            'direccion' => ['nullable', 'string', 'max:255'],
            'plan' => ['sometimes', 'required', Rule::in(Planes::codigos())],

            // El usuario con el que el dueño ingresa a la app.
            'dueno' => ['sometimes', 'array'],
            'dueno.name' => ['required_with:dueno', 'string', 'max:255'],
            'dueno.email' => [
                'required_with:dueno', 'string', 'email', 'max:255',
                Rule::unique('users', 'email')->ignore($empresa->dueno?->id),
            ],
            'dueno.password' => ['sometimes', 'string', Password::min(8)],
        ];
    }
}
