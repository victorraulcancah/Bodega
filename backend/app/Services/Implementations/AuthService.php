<?php

namespace App\Services\Implementations;

use App\Models\User;
use App\Repositories\Interfaces\UserRepositoryInterface;
use App\Services\Interfaces\AuthServiceInterface;
use App\Services\Interfaces\VerificadorAccesoInterface;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

class AuthService implements AuthServiceInterface
{
    public function __construct(
        private readonly UserRepositoryInterface $usuarios,
        private readonly VerificadorAccesoInterface $acceso,
    ) {}

    public function iniciarSesion(string $email, string $password, string $dispositivo): array
    {
        $usuario = $this->usuarios->findByEmail($email);

        if ($usuario === null || ! Hash::check($password, $usuario->password)) {
            throw ValidationException::withMessages([
                'email' => 'El correo o la contraseña no son correctos.',
            ]);
        }

        $this->acceso->verificar($usuario);

        return [
            'usuario' => $usuario,
            'token' => $usuario->createToken($dispositivo)->plainTextToken,
        ];
    }

    public function cerrarSesion(User $usuario): void
    {
        $usuario->currentAccessToken()->delete();
    }
}
