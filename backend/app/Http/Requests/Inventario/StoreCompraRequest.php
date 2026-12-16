<?php

namespace App\Http\Requests\Inventario;

use Illuminate\Foundation\Http\FormRequest;

/** Sirve para registrar una compra y para cotizarla. */
class StoreCompraRequest extends FormRequest
{
    /** @return array<string, mixed> */
    public function rules(): array
    {
        return [
            'referencia_externa' => ['nullable', 'string', 'max:64'],
            'proveedor_id' => ['nullable', 'integer'],
            // Al crédito queda en cuentas por pagar.
            'credito' => ['nullable', 'boolean'],
            'vence' => ['nullable', 'date_format:Y-m-d', 'after_or_equal:today'],
            // Al contado: con qué se pagó y, si fue en efectivo, si salió de la caja.
            'medio_pago_id' => ['nullable', 'integer'],
            'de_caja' => ['nullable', 'boolean'],
            // La mercadería todavía no llega: el stock entra al recibirla.
            'por_recibir' => ['nullable', 'boolean'],
            'lineas' => ['required', 'array', 'min:1', 'max:200'],
            'lineas.*.presentacion_id' => ['required', 'integer'],
            'lineas.*.cantidad' => ['required', 'numeric', 'gt:0', 'max:999999'],
            // Lo que costó cada uno, o lo pagado por toda la línea.
            'lineas.*.costo_unitario' => ['required_without:lineas.*.costo_total', 'numeric', 'gt:0', 'max:999999'],
            'lineas.*.costo_total' => ['nullable', 'numeric', 'gt:0', 'max:9999999'],
        ];
    }
}
