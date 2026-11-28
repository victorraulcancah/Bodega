<?php

namespace App\Models;

use App\Enums\MedioPago;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

/** Una nota de venta ya cobrada. */
#[Fillable([
    'empresa_id', 'usuario_id', 'numero', 'fecha', 'medio_pago', 'recibido', 'vuelto', 'cliente',
    'total', 'ganancia', 'referencia_externa',
])]
class Venta extends Model
{
    use PerteneceAEmpresa;

    protected function casts(): array
    {
        return [
            'numero' => 'integer',
            'fecha' => 'datetime',
            'medio_pago' => MedioPago::class,
            'recibido' => 'float',
            'vuelto' => 'float',
            'total' => 'float',
            'ganancia' => 'float',
        ];
    }

    public function lineas(): HasMany
    {
        return $this->hasMany(Movimiento::class)->orderBy('id');
    }

    /** Número interno; no es un comprobante de SUNAT. */
    public function numeroCompleto(): string
    {
        return sprintf('NV-%06d', $this->numero);
    }
}
