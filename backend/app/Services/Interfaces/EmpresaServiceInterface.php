<?php

namespace App\Services\Interfaces;

use App\Enums\EstadoEmpresa;
use App\Models\Empresa;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface EmpresaServiceInterface
{
    /** @param array{buscar?: ?string, situacion?: ?string} $filtros */
    public function listar(array $filtros, int $porPagina): LengthAwarePaginator;

    /** @return array<string, int> */
    public function resumen(): array;

    public function detalle(Empresa $empresa): Empresa;

    /**
     * Registra la empresa, su usuario dueño y el primer periodo de alquiler.
     *
     * @param  array<string, mixed>  $data
     */
    public function registrar(array $data): Empresa;

    /**
     * Cambia los datos de la empresa y, si viene `dueno`, el nombre, el correo y
     * (solo si se envía) la contraseña de su usuario dueño.
     *
     * @param  array<string, mixed>  $data
     */
    public function actualizar(Empresa $empresa, array $data): Empresa;

    public function cambiarEstado(Empresa $empresa, EstadoEmpresa $estado): Empresa;
}
