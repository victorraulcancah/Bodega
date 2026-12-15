<?php

namespace App\Models;

use App\Enums\TipoPago;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;

/** Plata que un cliente deja por adelantado; en negativo, la que se le devolvió. */
#[Fillable([
    'empresa_id', 'cliente_id', 'monto', 'medio_pago_id', 'medio_pago_nombre', 'medio_pago_tipo',
    'caja_movimiento_id', 'usuario_id', 'fecha', 'referencia_externa',
])]
class Anticipo extends Model
{
    use PerteneceAEmpresa;

    public $timestamps = false;

    protected function casts(): array
    {
        return [
            'monto' => 'float',
            'medio_pago_tipo' => TipoPago::class,
            'fecha' => 'datetime',
        ];
    }
}
