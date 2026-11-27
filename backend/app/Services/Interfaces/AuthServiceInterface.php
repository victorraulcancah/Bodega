<?php

namespace App\Services\Interfaces;

use App\Models\User;

interface AuthServiceInterface
{
    /** @return array{usuario: User, token: string} */
    public function iniciarSesion(string $email, string $password, string $dispositivo): array;

    public function cerrarSesion(User $usuario): void;
}
