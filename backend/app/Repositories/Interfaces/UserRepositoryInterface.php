<?php

namespace App\Repositories\Interfaces;

use App\Models\User;
use Illuminate\Database\Eloquent\Collection;

interface UserRepositoryInterface
{
    /** @return Collection<int, User> */
    public function all(): Collection;

    /** @return Collection<int, User> el dueño primero y luego sus empleados */
    public function deEmpresa(int $empresaId): Collection;

    public function find(int $id): ?User;

    public function findOrFail(int $id): User;

    public function findByEmail(string $email): ?User;

    /** @param array<string, mixed> $data */
    public function create(array $data): User;

    /** @param array<string, mixed> $data */
    public function update(User $user, array $data): User;

    public function delete(User $user): bool;
}
