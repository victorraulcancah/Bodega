<?php

namespace App\Repositories\Interfaces;

use App\Models\Empresa;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface EmpresaRepositoryInterface
{
    /** @param array{buscar?: ?string, situacion?: ?string} $filtros */
    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator;

    /** @return array{total: int, vigente: int, por_vencer: int, vencida: int, suspendida: int} */
    public function resumen(): array;

    /** Carga el dueño y la información de vencimiento. */
    public function cargarDetalle(Empresa $empresa): Empresa;

    /** Bloquea la fila hasta que termine la transacción actual. */
    public function bloquear(Empresa $empresa): void;

    /** @param array<string, mixed> $data */
    public function create(array $data): Empresa;

    /** @param array<string, mixed> $data */
    public function update(Empresa $empresa, array $data): Empresa;
}
