<?php

namespace App\Http\Resources;

use App\Models\ConfiguracionSunat;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * La clave SOL y el certificado nunca salen de la API.
 *
 * @mixin ConfiguracionSunat
 */
class ConfiguracionSunatResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        return [
            'ruc' => $request->user()->empresa->ruc,
            'razon_social' => $this->razon_social,
            'nombre_comercial' => $this->nombre_comercial,
            'direccion' => $this->direccion,
            'ubigeo' => $this->ubigeo,
            'departamento' => $this->departamento,
            'provincia' => $this->provincia,
            'distrito' => $this->distrito,
            'usuario_sol' => $this->usuario_sol,
            'entorno' => $this->entorno->value,
            'certificado' => [
                'titular' => $this->certificado_titular,
                'vigente_hasta' => $this->certificado_vence->toDateString(),
                'vencido' => $this->certificado_vence->endOfDay()->isPast(),
                'huella_sha256' => $this->certificado_huella,
            ],
        ];
    }
}
