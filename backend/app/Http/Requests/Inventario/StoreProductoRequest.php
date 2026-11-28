<?php

namespace App\Http\Requests\Inventario;

use App\Enums\UnidadBase;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreProductoRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'nombre' => ['required', 'string', 'max:150'],
            'categoria_id' => ['required', 'integer'],
            'subcategoria_id' => ['nullable', 'integer'],
            'marca_id' => ['nullable', 'integer'],
            'submarca_id' => ['nullable', 'integer'],
            'unidad_base' => ['required', Rule::enum(UnidadBase::class)],
            'tipo_igv' => ['nullable', Rule::in(['gravado', 'exonerado', 'inafecto'])],

            'presentaciones' => ['required', 'array', 'min:1', 'max:30'],
            // Solo al editar: cuál de las que ya tiene.
            'presentaciones.*.id' => ['nullable', 'integer'],
            'presentaciones.*.nombre' => ['required', 'string', 'max:60'],
            'presentaciones.*.codigo_sunat' => ['nullable', 'string', 'max:5'],
            'presentaciones.*.factor' => ['required', 'numeric', 'min:0.001', 'max:100000'],
            'presentaciones.*.se_compra' => ['required', 'boolean'],
            'presentaciones.*.se_vende' => ['required', 'boolean'],
            'presentaciones.*.precio_venta' => ['nullable', 'numeric', 'min:0', 'max:9999999'],
            'presentaciones.*.codigo_barras' => ['nullable', 'string', 'max:64', 'distinct:ignore_case'],
        ];
    }

    /** @return array<string, string> */
    public function messages(): array
    {
        return [
            'presentaciones.*.codigo_barras.distinct' => 'Ese código está repetido en este producto.',
        ];
    }
}
