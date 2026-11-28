<?php

namespace App\Http\Requests\Inventario;

use App\Enums\TipoClasificacion;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreClasificacionRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'tipo' => ['required', Rule::enum(TipoClasificacion::class)],
            'nombre' => ['required', 'string', 'max:80'],
            // Con padre se crea una submarca o subcategoría.
            'padre_id' => ['nullable', 'integer'],
        ];
    }
}
