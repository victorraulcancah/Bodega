<?php

namespace App\Models;

use App\Enums\TipoPago;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;

/** Una forma de pago que la bodega acepta. */
#[Fillable(['empresa_id', 'nombre', 'tipo', 'detalle', 'activo'])]
class MedioPago extends Model
{
    use PerteneceAEmpresa;

    protected $table = 'medios_pago';

    protected $attributes = [
        'activo' => true,
    ];

    protected function casts(): array
    {
        return [
            'tipo' => TipoPago::class,
            'activo' => 'boolean',
        ];
    }
}
