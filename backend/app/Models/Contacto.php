<?php

namespace App\Models;

use App\Enums\TipoContacto;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;

/** Un cliente o un proveedor de la bodega. */
#[Fillable(['empresa_id', 'tipo', 'nombre', 'documento', 'telefono', 'direccion', 'limite_credito', 'activo'])]
class Contacto extends Model
{
    use PerteneceAEmpresa;

    protected $attributes = ['activo' => true];

    protected function casts(): array
    {
        return [
            'tipo' => TipoContacto::class,
            'activo' => 'boolean',
            'limite_credito' => 'float',
        ];
    }
}
