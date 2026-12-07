<?php

namespace App\Models;

use App\Enums\TipoMovimiento;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** Una línea del kardex. */
#[Fillable([
    'empresa_id', 'producto_id', 'presentacion_id', 'usuario_id', 'compra_id', 'venta_id', 'tipo', 'fecha',
    'producto_nombre', 'presentacion_nombre', 'codigo_sunat', 'tipo_igv', 'cantidad', 'unidades_base', 'importe',
    'ganancia', 'stock_resultante', 'suelto', 'motivo', 'reemplazado_el', 'descuento', 'regalo',
])]
class Movimiento extends Model
{
    use PerteneceAEmpresa;

    public $timestamps = false;

    protected function casts(): array
    {
        return [
            'tipo' => TipoMovimiento::class,
            'fecha' => 'datetime',
            'cantidad' => 'float',
            'unidades_base' => 'float',
            'importe' => 'float',
            'ganancia' => 'float',
            'stock_resultante' => 'float',
            'suelto' => 'boolean',
            'presentacion_id' => 'integer',
            'descuento' => 'float',
            'regalo' => 'boolean',
            'reemplazado_el' => 'datetime',
        ];
    }

    public function producto(): BelongsTo
    {
        return $this->belongsTo(Producto::class);
    }
}
