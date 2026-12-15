<?php

namespace App\Http\Requests\Empresa;

use App\Http\Requests\Suscripcion\StoreSuscripcionRequest;
use App\Support\Planes;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\Validation\Rules\Password;

class StoreEmpresaRequest extends FormRequest
{
    protected function prepareForValidation(): void
    {
        $dueno = $this->input('dueno');

        if (is_array($dueno) && isset($dueno['email']) && is_string($dueno['email'])) {
            $dueno['email'] = Str::lower(trim($dueno['email']));
            $this->merge(['dueno' => $dueno]);
        }
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        $suscripcion = [];

        foreach (StoreSuscripcionRequest::reglas() as $campo => $reglas) {
            $suscripcion["suscripcion.{$campo}"] = $reglas;
        }

        return [
            'nombre' => ['required', 'string', 'max:150'],
            'ruc' => ['nullable', 'digits:11', 'unique:empresas,ruc'],
            'telefono' => ['nullable', 'string', 'max:20', 'regex:/^[0-9 +()-]+$/'],
            'direccion' => ['nullable', 'string', 'max:255'],
            'plan' => ['sometimes', 'required', Rule::in(Planes::codigos())],

            'dueno' => ['required', 'array'],
            'dueno.name' => ['required', 'string', 'max:255'],
            'dueno.email' => ['required', 'string', 'email', 'max:255', 'unique:users,email'],
            'dueno.password' => ['required', 'string', Password::min(8)],

            'suscripcion' => ['required', 'array'],
            ...$suscripcion,
        ];
    }
}
