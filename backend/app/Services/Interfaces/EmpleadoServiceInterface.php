<?php

namespace App\Services\Interfaces;

use App\Models\User;
use Illuminate\Database\Eloquent\Collection;

/** Los usuarios que el dueño crea en su bodega. */
interface EmpleadoServiceInterface
{
    public function listar(User $dueno): Collection;

    public function crear(User $dueno, array $data): User;

    public function actualizar(User $dueno, User $usuario, array $data): User;
}
