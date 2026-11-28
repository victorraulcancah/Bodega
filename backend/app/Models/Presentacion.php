<?php

namespace App\Models;

use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/** Una forma de comprar o vender un producto: "Saco 50 kg", "Caja x 48". */
#[Fillable([
    'empresa_id', 'producto_id', 'nombre', 'codigo_sunat', 'factor', 'se_compra', 'se_vende',
    'precio_venta', 'codigo_barras',
])]
class Presentacion extends Model
{
    use PerteneceAEmpresa;

    protected $table = 'presentaciones';

    protected function casts(): array
    {
        return [
            'producto_id' => 'integer',
            'factor' => 'float',
            'se_compra' => 'boolean',
            'se_vende' => 'boolean',
            'precio_venta' => 'float',
        ];
    }

    public function producto(): BelongsTo
    {
        return $this->belongsTo(Producto::class);
    }

    /** La presentación de la propia unidad base ("Kilo", "Unidad"). */
    public function esBase(): bool
    {
        return abs($this->factor - 1) < 0.0005;
    }
}
