<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['empresa_id', 'fecha_inicio', 'fecha_fin', 'monto', 'observacion'])]
class Suscripcion extends Model
{
    protected $table = 'suscripciones';

    protected function casts(): array
    {
        return [
            'fecha_inicio' => 'date:Y-m-d',
            'fecha_fin' => 'date:Y-m-d',
            'monto' => 'decimal:2',
        ];
    }

    public function empresa(): BelongsTo
    {
        return $this->belongsTo(Empresa::class);
    }

    /** Periodos que cubren el día de hoy. */
    public function scopeVigente(Builder $query): void
    {
        $hoy = today()->toDateString();

        $query->where('fecha_inicio', '<=', $hoy)->where('fecha_fin', '>=', $hoy);
    }
}
