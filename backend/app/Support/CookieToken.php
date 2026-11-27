<?php

namespace App\Support;

use Symfony\Component\HttpFoundation\Cookie;

/**
 * La cookie donde el panel web guarda su JWT. JavaScript no puede leerla
 * (HttpOnly) y el navegador no la envía desde otros sitios (SameSite=Strict).
 */
final class CookieToken
{
    public const NOMBRE = 'token';

    /** Sin "recordar" la cookie se borra al cerrar el navegador. */
    public static function crear(string $token, bool $recordar): Cookie
    {
        $minutos = $recordar ? (int) config('jwt.refresh_ttl') : 0;

        return cookie(self::NOMBRE, $token, $minutos, '/', null, request()->isSecure(), true, false, 'strict');
    }

    public static function borrar(): Cookie
    {
        return cookie()->forget(self::NOMBRE);
    }
}
