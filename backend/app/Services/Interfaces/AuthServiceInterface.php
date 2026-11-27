<?php

namespace App\Services\Interfaces;

use App\Exceptions\AccesoDenegadoException;
use App\Models\User;
use Illuminate\Contracts\Session\Session;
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
     * Sesión por cookie para el panel web, reservado al superadministrador.
     *
     * @throws AccesoDenegadoException
     */
    public function iniciarSesionWeb(User $usuario, bool $recordar, Session $sesion): void;

    /** Token para la aplicación móvil u otros clientes sin navegador. */
    public function crearToken(User $usuario, string $dispositivo): string;

    public function cerrarSesion(User $usuario, ?Session $sesion): void;
}
