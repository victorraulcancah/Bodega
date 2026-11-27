<?php

namespace App\Repositories\Implementations;

use App\Enums\EstadoEmpresa;
use App\Models\Empresa;
use App\Repositories\Interfaces\EmpresaRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;

class EmpresaRepository implements EmpresaRepositoryInterface
{
    private const SITUACIONES = ['vigente', 'por_vencer', 'vencida', 'suspendida'];

    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        $consulta = Empresa::query()
            ->with('dueno')
            ->withMax('suscripciones as vence_el', 'fecha_fin')
            ->withExists(['suscripciones as al_dia' => fn (Builder $q) => $q->vigente()]);

        if ($buscar = $filtros['buscar'] ?? null) {
            $consulta->where(fn (Builder $q) => $q
                ->where('nombre', 'like', "%{$buscar}%")
                ->orWhere('ruc', 'like', "%{$buscar}%"));
        }

        if ($situacion = $filtros['situacion'] ?? null) {
            $this->filtrarSituacion($consulta, $situacion);
        }

        return $consulta->latest('id')->paginate($porPagina)->withQueryString();
    }

    public function resumen(): array
    {
        $resumen = ['total' => Empresa::count()];

        foreach (self::SITUACIONES as $situacion) {
            $consulta = Empresa::query();
            $this->filtrarSituacion($consulta, $situacion);
            $resumen[$situacion] = $consulta->count();
        }

        return $resumen;
    }

    public function cargarDetalle(Empresa $empresa): Empresa
    {
        return $empresa
            ->load('dueno')
            ->loadMax('suscripciones as vence_el', 'fecha_fin')
            ->loadExists(['suscripciones as al_dia' => fn (Builder $q) => $q->vigente()]);
    }

    public function bloquear(Empresa $empresa): void
    {
        Empresa::whereKey($empresa->getKey())->lockForUpdate()->first();
    }

    public function create(array $data): Empresa
    {
        return Empresa::create($data);
    }

    public function update(Empresa $empresa, array $data): Empresa
    {
        $empresa->update($data);

        return $empresa;
    }

    /**
     * "vigente" incluye solo las que no están por vencer, para que
     * las cuatro situaciones no se superpongan.
     */
    private function filtrarSituacion(Builder $consulta, string $situacion): void
    {
        if ($situacion === 'suspendida') {
            $consulta->where('estado', EstadoEmpresa::Suspendida->value);

            return;
        }

        $consulta->where('estado', EstadoEmpresa::Activa->value);
        $alDia = fn (Builder $q) => $q->vigente();
        $limite = today()->addDays(Empresa::DIAS_AVISO)->toDateString();
        $pasaElAviso = fn (Builder $q) => $q->where('fecha_fin', '>', $limite);

        match ($situacion) {
            'vencida' => $consulta->whereDoesntHave('suscripciones', $alDia),
            'por_vencer' => $consulta
                ->whereHas('suscripciones', $alDia)
                ->whereDoesntHave('suscripciones', $pasaElAviso),
            'vigente' => $consulta
                ->whereHas('suscripciones', $alDia)
                ->whereHas('suscripciones', $pasaElAviso),
            default => $consulta->whereRaw('1 = 0'),
        };
    }
}
