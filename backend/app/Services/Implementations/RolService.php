<?php

namespace App\Services\Implementations;

use App\Models\RolBodega;
use App\Models\User;
use App\Repositories\Interfaces\RolRepositoryInterface;
use App\Services\Interfaces\RolServiceInterface;
use App\Support\Permisos;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Validation\ValidationException;

class RolService implements RolServiceInterface
{
    public function __construct(
        private readonly RolRepositoryInterface $roles,
    ) {}

    public function listar(): Collection
    {
        return $this->roles->todos();
    }

    public function crear(User $dueno, array $data): RolBodega
    {
        return $this->roles->crear([
            'empresa_id' => $dueno->empresa_id,
            ...$this->datos($data),
        ]);
    }

    public function actualizar(RolBodega $rol, array $data): RolBodega
    {
        return $this->roles->actualizar($rol, $this->datos($data, $rol->id));
    }

    public function eliminar(RolBodega $rol): void
    {
        if ($this->roles->tieneUsuarios($rol)) {
            throw ValidationException::withMessages([
                'rol' => 'Hay usuarios con este rol. Cámbiales el rol antes de borrarlo.',
            ]);
        }

        $this->roles->eliminar($rol);
    }

    /** @return array{nombre: string, permisos: array<int, string>} */
    private function datos(array $data, ?int $excepto = null): array
    {
        $nombre = trim($data['nombre']);

        if ($this->roles->existeNombre($nombre, $excepto)) {
            throw ValidationException::withMessages(['nombre' => 'Ya existe un rol con ese nombre.']);
        }

        return ['nombre' => $nombre, 'permisos' => Permisos::completar($data['permisos'])];
    }
}
