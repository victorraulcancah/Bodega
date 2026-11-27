<?php

namespace App\Http\Requests\Facturacion;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class EmitirComprobanteRequest extends FormRequest
{
    use ReglasDetalle;

    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'tipo' => ['required', Rule::in(['factura', 'boleta'])],
            'serie' => ['nullable', 'string', 'size:4'],
            'referencia_externa' => ['nullable', 'string', 'max:64'],
            'fecha_emision' => ['nullable', 'date_format:Y-m-d', 'before_or_equal:today'],
            'moneda' => ['nullable', Rule::in(['PEN', 'USD'])],

            'cliente' => ['nullable', 'array'],
            'cliente.tipo_doc' => ['nullable', Rule::in(['0', '1', '4', '6', '7'])],
            'cliente.num_doc' => ['nullable', 'string', 'max:15'],
            'cliente.nombre' => ['nullable', 'string', 'max:150'],
            'cliente.direccion' => ['nullable', 'string', 'max:255'],

            'forma_pago' => ['nullable', Rule::in(['contado', 'credito'])],
            'cuotas' => ['required_if:forma_pago,credito', 'array', 'max:36'],
            'cuotas.*.fecha' => ['required', 'date_format:Y-m-d', 'after_or_equal:today'],
            'cuotas.*.monto' => ['required', 'numeric', 'min:0.01'],

            'detalles' => ['required', 'array', 'min:1', 'max:200'],
            ...$this->reglasDetalle(),
        ];
    }

    public function withValidator($validator): void
    {
        $this->validarPrecios($validator);
    }
}
