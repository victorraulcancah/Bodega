<?php

namespace App\Http\Requests\Ventas;

use App\Enums\ModoSuelto;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class CotizarCorreccionRequest extends FormRequest
{
    /**
     * Cada línea es una que la venta ya tenía (`linea_id`, con `cantidad` o
     * `precio` si cambian) o una nueva, igual que al vender.
     *
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        $empaque = 'exclude_with:lineas.*.suelto';

        return [
            'lineas' => ['required', 'array', 'min:1', 'max:200'],
            'lineas.*.linea_id' => ['nullable', 'integer'],

            'lineas.*.presentacion_id' => [$empaque, 'required_without:lineas.*.linea_id', 'integer'],
            'lineas.*.cantidad' => [$empaque, 'required_without:lineas.*.linea_id', 'numeric', 'gt:0', 'max:999999'],
            'lineas.*.precio' => [$empaque, 'nullable', 'numeric', 'gt:0', 'max:999999'],

            'lineas.*.producto_id' => ['exclude_without:lineas.*.suelto', 'required', 'integer'],
            'lineas.*.suelto' => ['sometimes', 'array'],
            'lineas.*.suelto.modo' => ['required_with:lineas.*.suelto', Rule::enum(ModoSuelto::class)],
            'lineas.*.suelto.valor' => ['required_with:lineas.*.suelto', 'numeric', 'gt:0', 'max:999999'],
            'lineas.*.suelto.redondear' => ['nullable', 'boolean'],

            // Lo que se agrega puede llevar descuento o ir de regalo.
            'lineas.*.descuento' => ['nullable', 'array'],
            'lineas.*.descuento.tipo' => ['required_with:lineas.*.descuento', Rule::in(['monto', 'porcentaje'])],
            'lineas.*.descuento.valor' => ['required_with:lineas.*.descuento', 'numeric', 'gt:0', 'max:9999999'],
            'lineas.*.regalo' => ['nullable', 'boolean'],
        ];
    }
}
