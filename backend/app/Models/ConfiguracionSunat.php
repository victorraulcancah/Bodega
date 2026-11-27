<?php

namespace App\Models;

use App\Enums\EntornoSunat;
use App\Models\Concerns\PerteneceAEmpresa;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Model;

#[Fillable([
    'empresa_id', 'razon_social', 'nombre_comercial', 'direccion', 'ubigeo', 'departamento', 'provincia', 'distrito',
    'usuario_sol', 'clave_sol', 'certificado', 'certificado_titular', 'certificado_vence', 'certificado_huella', 'entorno',
])]
// Nunca salen en una respuesta, ni por descuido.
#[Hidden(['clave_sol', 'certificado'])]
class ConfiguracionSunat extends Model
{
    use PerteneceAEmpresa;

    protected $table = 'configuraciones_sunat';

    protected $attributes = [
        'entorno' => 'beta',
    ];

    protected function casts(): array
    {
        return [
            'usuario_sol' => 'encrypted',
            'clave_sol' => 'encrypted',
            'certificado' => 'encrypted',
            'certificado_vence' => 'date:Y-m-d',
            'entorno' => EntornoSunat::class,
        ];
    }
}
