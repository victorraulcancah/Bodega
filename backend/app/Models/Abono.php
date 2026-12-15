<?php

namespace App\Models;

use App\Enums\TipoAbono;
use App\Enums\TipoPago;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** Un pago a cuenta de una venta fiada o de una deuda. */
#[Fillable([
    'empresa_id', 'tipo', 'venta_id', 'deuda_id', 'monto', 'medio_pago_id', 'medio_pago_nombre',
    'medio_pago_tipo', 'de_anticipo', 'caja_movimiento_id', 'usuario_id', 'fecha', 'referencia_externa', 'anulado_el', 'anulado_por',
])]
class Abono extends Model
{
    use PerteneceAEmpresa;

    public $timestamps = false;

    protected function casts(): array
    {
        return [
            'tipo' => TipoAbono::class,
            'monto' => 'float',
            'de_anticipo' => 'boolean',
            'medio_pago_tipo' => TipoPago::class,
            'fecha' => 'datetime',
            'anulado_el' => 'datetime',
        ];
    }

    public function movimientoCaja(): BelongsTo
    {
        return $this->belongsTo(CajaMovimiento::class, 'caja_movimiento_id');
    }
}
