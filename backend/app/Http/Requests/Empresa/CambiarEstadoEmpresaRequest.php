<?php

namespace App\Http\Requests\Empresa;

use App\Enums\EstadoEmpresa;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class CambiarEstadoEmpresaRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'estado' => ['required', Rule::enum(EstadoEmpresa::class)],
        ];
    }
}
