<?php

namespace App\Models;

use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

/** Un turno de caja. */
#[Fillable([
    'empresa_id', 'abierta', 'monto_apertura', 'abierta_por', 'abierta_el', 'cerrada_por', 'cerrada_el',
    'monto_esperado', 'monto_contado', 'diferencia', 'observacion', 'cobros_cierre',
])]
class Caja extends Model
{
    use PerteneceAEmpresa;

    protected function casts(): array
    {
        return [
            'abierta' => 'boolean',
            'monto_apertura' => 'float',
            'abierta_el' => 'datetime',
            'cerrada_el' => 'datetime',
            'monto_esperado' => 'float',
            'monto_contado' => 'float',
            'diferencia' => 'float',
            'cobros_cierre' => 'array',
        ];
    }

    public function movimientos(): HasMany
    {
        return $this->hasMany(CajaMovimiento::class)->latest('id');
    }

    public function abiertaPor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'abierta_por');
    }

    public function cerradaPor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'cerrada_por');
    }
}
