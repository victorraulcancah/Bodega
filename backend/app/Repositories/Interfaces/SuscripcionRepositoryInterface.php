<?php

namespace App\Repositories\Interfaces;

use App\Models\Empresa;
use App\Models\Suscripcion;
use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Collection;

interface SuscripcionRepositoryInterface
{
    /** @return Collection<int, Suscripcion> del periodo más reciente al más antiguo */
    public function deEmpresa(Empresa $empresa): Collection;

    public function ultimaFechaFin(Empresa $empresa): ?CarbonImmutable;

    public function tieneVigente(int $empresaId): bool;

    /** @param array<string, mixed> $data */
    public function create(Empresa $empresa, array $data): Suscripcion;
}
