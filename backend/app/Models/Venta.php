<?php

namespace App\Models;

use App\Enums\TipoPago;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

/** Una nota de venta ya cobrada. */
#[Fillable([
    'empresa_id', 'usuario_id', 'caja_id', 'numero', 'fecha', 'medio_pago_id', 'medio_pago_nombre',
    'medio_pago_tipo', 'recibido', 'vuelto', 'cliente', 'total', 'ganancia', 'referencia_externa',
])]
class Venta extends Model
{
    use PerteneceAEmpresa;

    protected function casts(): array
    {
        return [
            'numero' => 'integer',
            'fecha' => 'datetime',
            'medio_pago_id' => 'integer',
            'medio_pago_tipo' => TipoPago::class,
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
