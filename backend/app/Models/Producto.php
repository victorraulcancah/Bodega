<?php

namespace App\Models;

use App\Enums\UnidadBase;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable([
    'empresa_id', 'nombre', 'categoria_id', 'subcategoria_id', 'marca_id', 'submarca_id',
    'unidad_base', 'tipo_igv', 'stock', 'costo_promedio', 'activo',
])]
class Producto extends Model
{
    use PerteneceAEmpresa;

    protected $attributes = [
        'stock' => 0,
        'costo_promedio' => 0,
        'activo' => true,
        'tipo_igv' => 'gravado',
    ];

    protected function casts(): array
    {
        return [
            'unidad_base' => UnidadBase::class,
            'stock' => 'float',
            'costo_promedio' => 'float',
            'activo' => 'boolean',
        ];
    }

    public function presentaciones(): HasMany
    {
        return $this->hasMany(Presentacion::class)->orderBy('factor')->orderBy('id');
    }

    public function categoria(): BelongsTo
    {
        return $this->belongsTo(Clasificacion::class, 'categoria_id');
    }

    public function subcategoria(): BelongsTo
    {
        return $this->belongsTo(Clasificacion::class, 'subcategoria_id');
    }

    public function marca(): BelongsTo
    {
        return $this->belongsTo(Clasificacion::class, 'marca_id');
    }

    public function submarca(): BelongsTo
    {
        return $this->belongsTo(Clasificacion::class, 'submarca_id');
    }
}
