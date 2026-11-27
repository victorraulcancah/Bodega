<?php

namespace App\Http\Requests\Facturacion;

use App\Enums\TipoComprobante;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;

class GuardarSerieRequest extends FormRequest
{
    protected function prepareForValidation(): void
    {
        $this->merge(['serie' => Str::upper((string) $this->input('serie'))]);
    }

    /** @return array<string, mixed> */
    public function rules(): array
    {
        // Factura empieza con F, boleta con B; las notas, con la de lo que modifican.
        $patron = match ($this->input('tipo')) {
            'factura' => '/^F[A-Z0-9]{3}$/',
            'boleta' => '/^B[A-Z0-9]{3}$/',
            default => '/^[FB][A-Z0-9]{3}$/',
        };

        return [
            'tipo' => ['required', Rule::in(array_map(fn (TipoComprobante $t) => $t->clave(), TipoComprobante::cases()))],
            'serie' => ['required', "regex:{$patron}"],
            'ultimo_numero' => ['required', 'integer', 'min:0', 'max:99999999'],
        ];
    }

    /** @return array<string, string> */
    public function messages(): array
    {
        return [
            'serie.regex' => 'La serie tiene 4 caracteres y empieza con F (facturas) o B (boletas).',
        ];
    }
}
