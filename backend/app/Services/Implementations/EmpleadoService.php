<?php

namespace App\Services\Implementations;

use App\Enums\Rol;
use App\Models\User;
use App\Repositories\Interfaces\RolRepositoryInterface;
use App\Repositories\Interfaces\UserRepositoryInterface;
use App\Services\Interfaces\EmpleadoServiceInterface;
use App\Services\Interfaces\PlanServiceInterface;
use Illuminate\Database\Eloquent\Collection;
use Illuminate\Support\Arr;
use Illuminate\Validation\ValidationException;

class EmpleadoService implements EmpleadoServiceInterface
{
    public function __construct(
        private readonly UserRepositoryInterface $usuarios,
        private readonly RolRepositoryInterface $roles,
        private readonly PlanServiceInterface $planes,
    ) {}

    public function listar(User $dueno): Collection
    {
        return $this->usuarios->deEmpresa($dueno->empresa_id);
    }

    public function crear(User $dueno, array $data): User
    {
        $this->exigirRol((int) $data['rol_id']);
        $this->planes->exigir($dueno->empresa, 'usuarios');

        // El tipo y la bodega no los elige quien envía los datos.
        return $this->usuarios->create([
            ...Arr::only($data, ['name', 'email', 'password', 'rol_id']),
            'empresa_id' => $dueno->empresa_id,
            'rol' => Rol::Vendedor,
        ])->refresh();
    }

    public function actualizar(User $dueno, User $usuario, array $data): User
    {
        // De otra bodega es como si no existiera.
        abort_unless($usuario->empresa_id === $dueno->empresa_id, 404);

        if ($usuario->rol !== Rol::Vendedor) {
            throw ValidationException::withMessages(['usuario' => 'La cuenta del dueño no se cambia aquí.']);
        }

        if (isset($data['rol_id'])) {
            $this->exigirRol((int) $data['rol_id']);
        }

        // Volver a activar a alguien también ocupa un lugar del plan.
        if (($data['activo'] ?? false) && ! $usuario->activo) {
            $this->planes->exigir($dueno->empresa, 'usuarios');
        }

        $cambios = Arr::only($data, ['name', 'rol_id', 'activo', 'password']);

        if (blank($cambios['password'] ?? null)) {
            unset($cambios['password']);
        }

        return $this->usuarios->update($usuario, $cambios);
    }

    private function exigirRol(int $id): void
    {
        // La búsqueda solo ve los roles de la bodega de quien pregunta.
        if ($this->roles->buscar($id) === null) {
            throw ValidationException::withMessages(['rol_id' => 'Elige un rol de tu bodega.']);
        }
    }
}
