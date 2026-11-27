<?php

namespace App\Services\Interfaces;

use App\Models\User;
use Illuminate\Database\Eloquent\Collection;

interface UserServiceInterface
{
    /** @return Collection<int, User> */
    public function list(): Collection;

    public function get(int $id): User;

    /** @param array<string, mixed> $data */
    public function create(array $data): User;

    /** @param array<string, mixed> $data */
    public function update(int $id, array $data): User;

    public function delete(int $id): bool;
}
