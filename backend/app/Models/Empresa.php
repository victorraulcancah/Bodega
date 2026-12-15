<?php

namespace App\Models;

use App\Enums\EstadoEmpresa;
use App\Enums\Rol;
use Database\Factories\EmpresaFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

#[Fillable(['nombre', 'ruc', 'telefono', 'direccion', 'estado', 'plan'])]
class Empresa extends Model
{
    /** @use HasFactory<EmpresaFactory> */
    use HasFactory;

    /** Días antes del vencimiento en que una empresa se marca "por vencer". */
    public const DIAS_AVISO = 7;

    protected $attributes = [
        'estado' => 'activa',
    ];

    protected function casts(): array
    {
        return [
            'estado' => EstadoEmpresa::class,
        ];
    }

    public function suscripciones(): HasMany
    {
        return $this->hasMany(Suscripcion::class);
    }

    public function usuarios(): HasMany
    {
        return $this->hasMany(User::class);
    }

    public function dueno(): HasOne
    {
        return $this->hasOne(User::class)->where('rol', Rol::Dueno->value);
    }
}
