<?php

namespace App\Http\Resources;

use App\Enums\EstadoEmpresa;
use App\Models\Empresa;
use App\Support\Planes;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * Requiere la empresa cargada con EmpresaRepository (vence_el y al_dia).
 *
 * @mixin Empresa
 */
class EmpresaResource extends JsonResource
{
    /** @return array<string, mixed> */
    public function toArray(Request $request): array
    {
        $venceEl = $this->vence_el ? CarbonImmutable::parse($this->vence_el)->startOfDay() : null;
        $dias = $venceEl ? (int) CarbonImmutable::today()->diffInDays($venceEl) : null;

        return [
            'id' => $this->id,
            'nombre' => $this->nombre,
            'ruc' => $this->ruc,
            'telefono' => $this->telefono,
            'direccion' => $this->direccion,
            'plan' => $this->plan,
            'plan_nombre' => Planes::de($this->resource)['nombre'],
            // Solo en el detalle: lo que la bodega ha usado de su plan.
            'uso_plan' => $this->when($this->resource->getAttribute('uso_plan') !== null, fn () => $this->resource->getAttribute('uso_plan')),
            'estado' => $this->estado->value,
            'situacion' => $this->situacion($dias),
            'vence_el' => $venceEl?->toDateString(),
            'dias_restantes' => $dias,
            'dueno' => $this->whenLoaded('dueno', fn () => $this->dueno ? [
                'id' => $this->dueno->id,
                'name' => $this->dueno->name,
                'email' => $this->dueno->email,
            ] : null),
            'creada_el' => $this->created_at?->toIso8601String(),
        ];
    }

    private function situacion(?int $dias): string
    {
        return match (true) {
            $this->estado === EstadoEmpresa::Suspendida => 'suspendida',
            ! $this->al_dia => 'vencida',
            $dias <= Empresa::DIAS_AVISO => 'por_vencer',
            default => 'vigente',
        };
    }
}
