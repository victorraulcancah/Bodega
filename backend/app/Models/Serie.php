<?php

namespace App\Models;

use App\Enums\EntornoSunat;
use App\Enums\TipoComprobante;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;

#[Fillable(['empresa_id', 'entorno', 'tipo_doc', 'serie', 'ultimo_numero'])]
class Serie extends Model
{
    use PerteneceAEmpresa;

    protected $table = 'series';

    protected function casts(): array
    {
        return [
            'entorno' => EntornoSunat::class,
            'tipo_doc' => TipoComprobante::class,
            'ultimo_numero' => 'integer',
        ];
    }
}
