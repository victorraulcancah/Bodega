<?php

namespace App\Models;

use App\Enums\TipoMovimiento;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

#[Fillable([
    'empresa_id', 'usuario_id', 'proveedor_id', 'fecha', 'total', 'referencia_externa',
    'anulada_el', 'anulada_por', 'motivo_anulacion',
    'medio_pago_id', 'medio_pago_nombre', 'medio_pago_tipo', 'caja_movimiento_id',
    'por_recibir', 'recibida_el', 'pagos', 'recepciones', 'no_llego', 'devoluciones',
])]
class Compra extends Model
{
    use PerteneceAEmpresa;

    protected function casts(): array
    {
        return [
            'fecha' => 'datetime',
            'total' => 'float',
            'proveedor_id' => 'integer',
            'anulada_el' => 'datetime',
            'por_recibir' => 'array',
            'pagos' => 'array',
            'recepciones' => 'array',
            'no_llego' => 'array',
            'devoluciones' => 'array',
            'recibida_el' => 'datetime',
        ];
    }

    public function lineas(): HasMany
    {
        return $this->hasMany(Movimiento::class)->where('tipo', TipoMovimiento::Compra->value)->orderBy('id');
    }

    public function proveedor(): BelongsTo
    {
        return $this->belongsTo(Contacto::class, 'proveedor_id');
    }

    /** Lo que queda por pagar, si fue al crédito. */
    public function deuda(): HasOne
    {
        return $this->hasOne(Deuda::class);
    }

    /** La salida de la caja, si se pagó con el efectivo del cajón. */
    public function movimientoCaja(): BelongsTo
    {
        return $this->belongsTo(CajaMovimiento::class, 'caja_movimiento_id');
    }

    public function anuladaPor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'anulada_por');
    }
}
