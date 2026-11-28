<?php

namespace App\Repositories\Interfaces;

use App\Models\RolBodega;
use Illuminate\Database\Eloquent\Collection;

interface RolRepositoryInterface
{
    /** Con cuántos usuarios tiene cada uno. */
    public function todos(): Collection;

    public function buscar(int $id): ?RolBodega;

    public function existeNombre(string $nombre, ?int $excepto = null): bool;

    public function crear(array $data): RolBodega;

    public function actualizar(RolBodega $rol, array $data): RolBodega;

    public function tieneUsuarios(RolBodega $rol): bool;

    public function eliminar(RolBodega $rol): void;
}
