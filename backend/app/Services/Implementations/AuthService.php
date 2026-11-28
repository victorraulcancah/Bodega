<?php

namespace App\Services\Implementations;

use App\Exceptions\AccesoDenegadoException;
use App\Models\User;
use App\Repositories\Interfaces\UserRepositoryInterface;
use App\Services\Interfaces\AuthServiceInterface;
use App\Services\Interfaces\VerificadorAccesoInterface;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;
use PHPOpenSourceSaver\JWTAuth\Exceptions\JWTException;
use PHPOpenSourceSaver\JWTAuth\JWTAuth;

class AuthService implements AuthServiceInterface
{
    public function __construct(
        private readonly UserRepositoryInterface $usuarios,
        private readonly VerificadorAccesoInterface $acceso,
        private readonly JWTAuth $jwt,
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

    public function exigirAccesoAlPanel(User $usuario): void
    {
        if (! $usuario->esSuperAdmin()) {
            throw new AccesoDenegadoException(
                'solo_administrador',
                'Este panel es solo para el administrador. Ingresa desde la aplicación.',
            );
        }
    }

    public function emitirToken(User $usuario, bool $recordar = false): string
    {
        return $this->jwt->claims(['recordar' => $recordar])->fromUser($usuario);
    }

    public function renovarToken(): array
    {
        try {
            $token = $this->jwt->parseToken()->refresh();
            $datos = $this->jwt->setToken($token)->getPayload();
        } catch (JWTException) {
            throw new AuthenticationException('La sesión terminó. Ingresa de nuevo.');
        }

        $usuario = $this->usuarios->find((int) $datos->get('sub'));

        if ($usuario === null) {
            throw new AuthenticationException('La sesión terminó. Ingresa de nuevo.');
        }

        // Una empresa suspendida o vencida no puede alargar su acceso.
        try {
            $this->acceso->verificar($usuario);
        } catch (AccesoDenegadoException $e) {
            $this->jwt->setToken($token)->invalidate();

            throw $e;
        }

        return ['usuario' => $usuario, 'token' => $token, 'recordar' => (bool) $datos->get('recordar')];
    }

    public function actualizarPerfil(User $usuario, array $data): User
    {
        return $this->usuarios->update($usuario, ['name' => trim($data['name'])]);
    }

    public function cambiarClave(User $usuario, string $password): void
    {
        // La encripta el cast 'hashed' del modelo.
        $this->usuarios->update($usuario, ['password' => $password]);
    }

    public function cerrarSesion(): void
    {
        $manager = $this->jwt->manager();

        try {
            $token = $this->jwt->parseToken()->getToken();
            // Así también se anula un token expirado que aún podría renovarse.
            $manager->setRefreshFlow(true)->invalidate($token);
        } catch (JWTException) {
            // Sin token o ya anulado: no queda nada que cerrar.
        } finally {
            $manager->setRefreshFlow(false);
            $this->jwt->unsetToken();
        }
    }
}
