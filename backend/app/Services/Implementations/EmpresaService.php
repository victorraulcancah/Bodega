<?php

namespace App\Services\Implementations;

use App\Enums\EstadoEmpresa;
use App\Enums\Rol;
use App\Models\Empresa;
use App\Repositories\Interfaces\EmpresaRepositoryInterface;
use App\Repositories\Interfaces\UserRepositoryInterface;
use App\Services\Interfaces\EmpresaServiceInterface;
use App\Services\Interfaces\NotificadorInterface;
use App\Services\Interfaces\SuscripcionServiceInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\DB;

class EmpresaService implements EmpresaServiceInterface
{
    public function __construct(
        private readonly EmpresaRepositoryInterface $empresas,
        private readonly UserRepositoryInterface $usuarios,
        private readonly SuscripcionServiceInterface $suscripciones,
        private readonly NotificadorInterface $notificador,
    ) {}

    public function listar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->empresas->paginar($filtros, $porPagina);
    }

    public function resumen(): array
    {
        return $this->empresas->resumen();
    }

    public function detalle(Empresa $empresa): Empresa
    {
        return $this->empresas->cargarDetalle($empresa);
    }

    public function registrar(array $data): Empresa
    {
        // Todo o nada: no debe quedar una empresa sin dueño o sin periodo.
        $empresa = DB::transaction(function () use ($data) {
            $empresa = $this->empresas->create(Arr::only($data, ['nombre', 'ruc', 'telefono', 'direccion', 'plan']));

            $this->usuarios->create([
                ...Arr::only($data['dueno'], ['name', 'email', 'password']),
                'empresa_id' => $empresa->id,
                'rol' => Rol::Dueno,
            ]);

            $this->suscripciones->renovar($empresa, $data['suscripcion']);

            return $empresa;
        });

        return $this->detalle($empresa);
    }

    public function actualizar(Empresa $empresa, array $data): Empresa
    {
        DB::transaction(function () use ($empresa, $data) {
            $this->empresas->update($empresa, Arr::except($data, 'dueno'));

            $dueno = $empresa->dueno;

            if ($dueno !== null && isset($data['dueno'])) {
                // La contraseña, si viene, la encripta el cast 'hashed' del modelo.
                $this->usuarios->update($dueno, Arr::only($data['dueno'], ['name', 'email', 'password']));
            }
        });

        return $this->detalle($empresa->refresh());
    }

    public function cambiarEstado(Empresa $empresa, EstadoEmpresa $estado): Empresa
    {
        $this->empresas->update($empresa, ['estado' => $estado]);
        $this->notificador->empresaActualizada($empresa);

        return $this->detalle($empresa);
    }
}
