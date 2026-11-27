<?php

namespace App\Services\Implementations;

use App\Models\User;
use App\Repositories\Interfaces\UserRepositoryInterface;
use App\Services\Interfaces\UserServiceInterface;
use Illuminate\Database\Eloquent\Collection;

class UserService implements UserServiceInterface
{
    public function __construct(
        private readonly UserRepositoryInterface $users,
    ) {}

    public function list(): Collection
    {
        return $this->users->all();
    }

    public function get(int $id): User
    {
        return $this->users->findOrFail($id);
    }

    public function create(array $data): User
    {
        // La contraseña la encripta el cast 'hashed' del modelo User.
        return $this->users->create($data);
    }

    public function update(int $id, array $data): User
    {
        return $this->users->update($this->users->findOrFail($id), $data);
    }

    public function delete(int $id): bool
    {
        return $this->users->delete($this->users->findOrFail($id));
    }
}
