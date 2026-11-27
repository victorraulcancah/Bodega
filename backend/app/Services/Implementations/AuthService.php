<?php

namespace App\Services\Implementations;

use App\Exceptions\AccesoDenegadoException;
use App\Models\User;
use App\Repositories\Interfaces\UserRepositoryInterface;
use App\Services\Interfaces\AuthServiceInterface;
use App\Services\Interfaces\VerificadorAccesoInterface;
use Illuminate\Contracts\Session\Session;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;
use Laravel\Sanctum\PersonalAccessToken;

class AuthService implements AuthServiceInterface
{
    public function __construct(
        private readonly UserRepositoryInterface $usuarios,
        private readonly VerificadorAccesoInterface $acceso,
    ) {}

    public function autenticar(string $email, string $password): User
    {
        $usuario = $this->usuarios->findByEmail($email);

        if ($usuario === null || ! Hash::check($password, $usuario->password)) {
            throw ValidationException::withMessages([
                'email' => 'El correo o la contraseña no son correctos.',
            ]);
        }

        $this->acceso->verificar($usuario);

        return $usuario;
    }

    public function iniciarSesionWeb(User $usuario, bool $recordar, Session $sesion): void
    {
        if (! $usuario->esSuperAdmin()) {
            throw new AccesoDenegadoException(
                'solo_administrador',
                'Este panel es solo para el administrador. Ingresa desde la aplicación.',
            );
        }

        Auth::guard('web')->login($usuario, $recordar);

        // Evita que se reutilice un identificador de sesión anterior al login.
        $sesion->regenerate();
    }

    public function crearToken(User $usuario, string $dispositivo): string
    {
        return $usuario->createToken($dispositivo)->plainTextToken;
    }

    public function cerrarSesion(User $usuario, ?Session $sesion): void
    {
        $token = $usuario->currentAccessToken();

        // Con token se revoca solo ese; con cookie se cierra la sesión del navegador.
        if ($token instanceof PersonalAccessToken) {
            $token->delete();

            return;
        }

        Auth::guard('web')->logout();
        $sesion?->invalidate();
        $sesion?->regenerateToken();
    }
}
