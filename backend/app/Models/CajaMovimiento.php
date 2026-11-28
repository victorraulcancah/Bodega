<?php

namespace App\Models;

use App\Enums\TipoCaja;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** Un ingreso o egreso de efectivo. */
#[Fillable([
    'empresa_id', 'caja_id', 'usuario_id', 'tipo', 'monto', 'motivo', 'fecha', 'referencia_externa',
    'automatico', 'anulado_el', 'anulado_por',
])]
class CajaMovimiento extends Model
{
    use PerteneceAEmpresa;

    public $timestamps = false;

    protected function casts(): array
    {
        return [
            'caja_id' => 'integer',
            'tipo' => TipoCaja::class,
            'monto' => 'float',
            'fecha' => 'datetime',
            'automatico' => 'boolean',
            'anulado_el' => 'datetime',
        ];
    }

    public function caja(): BelongsTo
    {
        return $this->belongsTo(Caja::class);
    }

    public function usuario(): BelongsTo
    {
        return $this->belongsTo(User::class, 'usuario_id');
    }
}
