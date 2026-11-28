<?php

namespace App\Services\Interfaces;

use App\Exceptions\AccesoDenegadoException;
use App\Models\User;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Validation\ValidationException;

interface AuthServiceInterface
{
    /**
     * Comprueba las credenciales y que el usuario tenga acceso vigente.
     *
     * @throws ValidationException
     * @throws AccesoDenegadoException
     */
    public function autenticar(string $email, string $password): User;

    /**
     * El panel web está reservado al superadministrador.
     *
     * @throws AccesoDenegadoException
     */
    public function exigirAccesoAlPanel(User $usuario): void;

    /** @param bool $recordar se conserva al renovar el token */
    public function emitirToken(User $usuario, bool $recordar = false): string;

    /**
     * Cambia el token actual (aunque haya expirado, dentro del plazo de
     * renovación) por uno nuevo. El anterior deja de servir.
     *
     * @return array{usuario: User, token: string, recordar: bool}
     *
     * @throws AuthenticationException
     * @throws AccesoDenegadoException
     */
    public function renovarToken(): array;

    /** Lo que cada quien puede cambiar de su propia cuenta. */
    public function actualizarPerfil(User $usuario, array $data): User;

    public function cambiarClave(User $usuario, string $password): void;

    /** Anula el token actual para que no pueda usarse ni renovarse. */
    public function cerrarSesion(): void;
}
