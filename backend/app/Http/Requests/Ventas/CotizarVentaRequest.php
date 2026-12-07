<?php

namespace App\Http\Requests\Ventas;

use App\Enums\ModoSuelto;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class CotizarVentaRequest extends FormRequest
{
    /**
     * Cada línea es de un empaque (`presentacion_id`, `cantidad`, `precio`) o
     * suelta (`producto_id`, `suelto`).
     *
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'lineas' => ['required', 'array', 'min:1', 'max:200'],

            'lineas.*.presentacion_id' => ['exclude_with:lineas.*.suelto', 'required', 'integer'],
            'lineas.*.cantidad' => ['exclude_with:lineas.*.suelto', 'required', 'numeric', 'gt:0', 'max:999999'],
            // Sin precio se cobra el de la presentación.
            'lineas.*.precio' => ['exclude_with:lineas.*.suelto', 'nullable', 'numeric', 'gt:0', 'max:999999'],

            'lineas.*.producto_id' => ['exclude_without:lineas.*.suelto', 'required', 'integer'],
            'lineas.*.suelto' => ['sometimes', 'array'],
            'lineas.*.suelto.modo' => ['required_with:lineas.*.suelto', Rule::enum(ModoSuelto::class)],
            'lineas.*.suelto.valor' => ['required_with:lineas.*.suelto', 'numeric', 'gt:0', 'max:999999'],
            'lineas.*.suelto.redondear' => ['nullable', 'boolean'],

            // Rebajas: de una línea, de toda la venta, o lo que se regala.
            'lineas.*.descuento' => ['nullable', 'array'],
            'lineas.*.descuento.tipo' => ['required_with:lineas.*.descuento', Rule::in(['monto', 'porcentaje'])],
            'lineas.*.descuento.valor' => ['required_with:lineas.*.descuento', 'numeric', 'gt:0', 'max:9999999'],
            'lineas.*.regalo' => ['nullable', 'boolean'],
            'descuento' => ['nullable', 'array'],
            'descuento.tipo' => ['required_with:descuento', Rule::in(['monto', 'porcentaje'])],
            'descuento.valor' => ['required_with:descuento', 'numeric', 'gt:0', 'max:9999999'],
        ];
    }
}
