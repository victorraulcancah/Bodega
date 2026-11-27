<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;

/** Se consulta siempre a través de su comprobante, que ya está limitado por empresa. */
#[Fillable([
    'codigo', 'descripcion', 'unidad', 'cantidad', 'precio_unitario', 'valor_unitario', 'valor_gratuito',
    'afectacion', 'base', 'igv', 'total',
])]
class ComprobanteDetalle extends Model
{
    public $timestamps = false;

    protected function casts(): array
    {
        return [
            'cantidad' => 'float',
            'precio_unitario' => 'float',
            'valor_unitario' => 'float',
            'valor_gratuito' => 'float',
            'base' => 'float',
            'igv' => 'float',
            'total' => 'float',
        ];
    }
}
