<?php

namespace App\Models;

use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

/** Un rol creado por la bodega ("Cajero", "Almacenero"). */
#[Fillable(['empresa_id', 'nombre', 'permisos'])]
class RolBodega extends Model
{
    use PerteneceAEmpresa;

    protected $table = 'roles';

    protected function casts(): array
    {
        return [
            'permisos' => 'array',
        ];
    }

    public function usuarios(): HasMany
    {
        return $this->hasMany(User::class, 'rol_id');
    }
}
