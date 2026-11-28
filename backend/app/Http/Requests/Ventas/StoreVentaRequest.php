<?php

namespace App\Http\Requests\Ventas;

use App\Enums\MedioPago;
use Illuminate\Validation\Rule;

class StoreVentaRequest extends CotizarVentaRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            ...parent::rules(),
            'referencia_externa' => ['nullable', 'string', 'max:64'],
            'medio_pago' => ['required', Rule::enum(MedioPago::class)],
            'recibido' => ['required_if:medio_pago,efectivo', 'nullable', 'numeric', 'min:0', 'max:9999999'],
            'cliente' => ['required_if:medio_pago,fiado', 'nullable', 'string', 'max:150'],
        ];
    }
}
