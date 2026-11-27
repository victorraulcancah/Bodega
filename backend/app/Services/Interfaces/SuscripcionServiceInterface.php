<?php

namespace App\Services\Interfaces;

use App\Models\Empresa;
use App\Models\Suscripcion;
use Illuminate\Database\Eloquent\Collection;

interface SuscripcionServiceInterface
{
    /** @return Collection<int, Suscripcion> */
    public function historial(Empresa $empresa): Collection;

    /**
     * Agrega un periodo. Si aún hay uno en curso, empieza al día siguiente
     * de su fin para que no se pierdan días.
     *
     * @param array{meses: int, monto: float|int|string, observacion?: ?string} $data
     */
    public function renovar(Empresa $empresa, array $data): Suscripcion;
}
