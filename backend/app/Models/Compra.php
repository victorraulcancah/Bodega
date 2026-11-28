<?php

namespace App\Models;

use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable(['empresa_id', 'usuario_id', 'fecha', 'total', 'referencia_externa'])]
class Compra extends Model
{
    use PerteneceAEmpresa;

    protected function casts(): array
    {
        return [
            'fecha' => 'datetime',
            'total' => 'float',
        ];
    }

    public function lineas(): HasMany
    {
        return $this->hasMany(Movimiento::class)->orderBy('id');
    }
}
