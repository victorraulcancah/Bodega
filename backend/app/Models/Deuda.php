<?php

namespace App\Models;

use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

/** Algo que la bodega le debe a un proveedor. */
#[Fillable([
    'empresa_id', 'proveedor_id', 'compra_id', 'usuario_id', 'concepto', 'monto', 'fecha', 'vence', 'anulada_el',
])]
class Deuda extends Model
{
    use PerteneceAEmpresa;

    protected function casts(): array
    {
        return [
            'proveedor_id' => 'integer',
            'compra_id' => 'integer',
            'monto' => 'float',
            'fecha' => 'datetime',
            'vence' => 'date',
            'anulada_el' => 'datetime',
        ];
    }

    public function proveedor(): BelongsTo
    {
        return $this->belongsTo(Contacto::class, 'proveedor_id');
    }

    public function abonos(): HasMany
    {
        return $this->hasMany(Abono::class)->orderBy('id');
    }
}
