<?php

namespace App\Services\Implementations;

use App\Models\Empresa;
use App\Models\Suscripcion;
use App\Repositories\Interfaces\EmpresaRepositoryInterface;
use App\Repositories\Interfaces\SuscripcionRepositoryInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Interfaces\SuscripcionServiceInterface;
use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Support\Facades\DB;

class SuscripcionService implements SuscripcionServiceInterface
{
    public function __construct(
        private readonly SuscripcionRepositoryInterface $suscripciones,
        private readonly EmpresaRepositoryInterface $empresas,
        private readonly NotificadorInterface $notificador,
    ) {}

    public function historial(Empresa $empresa): Collection
    {
        return $this->suscripciones->deEmpresa($empresa);
    }

    public function renovar(Empresa $empresa, array $data): Suscripcion
    {
        $suscripcion = DB::transaction(function () use ($empresa, $data) {
            // Evita que dos renovaciones simultáneas generen periodos superpuestos.
            $this->empresas->bloquear($empresa);

            $hoy = CarbonImmutable::today();
            $ultimoFin = $this->suscripciones->ultimaFechaFin($empresa);
            $inicio = $ultimoFin !== null && $ultimoFin->gte($hoy) ? $ultimoFin->addDay() : $hoy;
            $fin = $inicio->addMonthsNoOverflow((int) $data['meses'])->subDay();

            return $this->suscripciones->create($empresa, [
                'fecha_inicio' => $inicio->toDateString(),
                'fecha_fin' => $fin->toDateString(),
                'monto' => $data['monto'],
                'observacion' => $data['observacion'] ?? null,
            ]);
        });

        $this->notificador->empresaActualizada($empresa);

        return $suscripcion;
    }
}
