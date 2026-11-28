<?php

namespace App\Repositories\Implementations;

use App\Models\RolBodega;
use App\Repositories\Interfaces\RolRepositoryInterface;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Collection;

class RolRepository implements RolRepositoryInterface
{
    public function todos(): Collection
    {
        return RolBodega::withCount('usuarios')->orderBy('nombre')->get();
    }

    public function buscar(int $id): ?RolBodega
    {
        return RolBodega::find($id);
    }

    public function existeNombre(string $nombre, ?int $excepto = null): bool
    {
        return RolBodega::where('nombre', $nombre)
            ->when($excepto, fn (Builder $q, int $id) => $q->whereKeyNot($id))
            ->exists();
    }

    public function crear(array $data): RolBodega
    {
        return RolBodega::create($data);
    }

    public function actualizar(RolBodega $rol, array $data): RolBodega
    {
        $rol->update($data);

        return $rol;
    }

    public function tieneUsuarios(RolBodega $rol): bool
    {
        return $rol->usuarios()->exists();
    }

    public function eliminar(RolBodega $rol): void
    {
        $rol->delete();
    }
}
