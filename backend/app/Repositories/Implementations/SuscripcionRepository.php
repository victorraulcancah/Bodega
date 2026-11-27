<?php

namespace App\Repositories\Implementations;

use App\Models\Empresa;
use App\Models\Suscripcion;
use App\Repositories\Interfaces\SuscripcionRepositoryInterface;
use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Collection;

class SuscripcionRepository implements SuscripcionRepositoryInterface
{
    public function deEmpresa(Empresa $empresa): Collection
    {
        return $empresa->suscripciones()->orderByDesc('fecha_fin')->get();
    }

    public function ultimaFechaFin(Empresa $empresa): ?CarbonImmutable
    {
        $fecha = $empresa->suscripciones()->max('fecha_fin');

        return $fecha === null ? null : CarbonImmutable::parse($fecha)->startOfDay();
    }

    public function tieneVigente(int $empresaId): bool
    {
        return Suscripcion::where('empresa_id', $empresaId)->vigente()->exists();
    }

    public function create(Empresa $empresa, array $data): Suscripcion
    {
        return $empresa->suscripciones()->create($data);
    }
}
