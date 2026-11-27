<?php

namespace App\Http\Requests\Facturacion;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class EmitirNotaRequest extends FormRequest
{
    use ReglasDetalle;

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'tipo' => ['required', Rule::in(['nota_credito', 'nota_debito'])],
            'comprobante_id' => ['required', 'integer'],
            'motivo_codigo' => ['required', 'string', 'size:2'],
            'motivo_descripcion' => ['nullable', 'string', 'max:250'],
            'serie' => ['nullable', 'string', 'size:4'],
            'referencia_externa' => ['nullable', 'string', 'max:64'],
            'fecha_emision' => ['nullable', 'date_format:Y-m-d', 'before_or_equal:today'],
            // Se puede omitir en una anulación o devolución total.
            'detalles' => ['nullable', 'array', 'min:1', 'max:200'],
            ...$this->reglasDetalle(),
        ];
    }

    public function withValidator($validator): void
    {
        $this->validarPrecios($validator);
    }
}
