<?php

namespace App\Services\Interfaces;

use App\Models\RolBodega;
use App\Models\User;
use Illuminate\Database\Eloquent\Collection;

interface RolServiceInterface
{
    public function listar(): Collection;

    public function crear(User $dueno, array $data): RolBodega;

    public function actualizar(RolBodega $rol, array $data): RolBodega;

    /** Solo si nadie lo usa. */
    public function eliminar(RolBodega $rol): void;
}
