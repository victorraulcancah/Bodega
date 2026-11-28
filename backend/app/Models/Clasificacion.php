<?php

namespace App\Models;

use App\Enums\TipoClasificacion;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

/** Una marca o categoría; las que tienen padre son submarcas o subcategorías. */
#[Fillable(['empresa_id', 'tipo', 'padre_id', 'nombre'])]
class Clasificacion extends Model
{
    use PerteneceAEmpresa;

    protected $table = 'clasificaciones';

    protected function casts(): array
    {
        return [
            'tipo' => TipoClasificacion::class,
            'padre_id' => 'integer',
        ];
    }

    public function hijas(): HasMany
    {
        return $this->hasMany(self::class, 'padre_id')->orderBy('nombre');
    }
}
