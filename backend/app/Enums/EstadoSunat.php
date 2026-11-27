<?php

namespace App\Enums;

enum EstadoSunat: string
{
    /** Firmado, todavía sin respuesta de SUNAT. */
    case Pendiente = 'pendiente';
    case Aceptado = 'aceptado';
    /** Aceptado con observaciones. Es válido. */
    case Observado = 'observado';
    /** SUNAT no lo admite: se debe emitir uno nuevo. */
    case Rechazado = 'rechazado';
    /** No se pudo entregar (conexión, clave SOL, SUNAT caída). Se puede reenviar. */
    case Error = 'error';

    public function sePuedeEnviar(): bool
    {
        return $this === self::Pendiente || $this === self::Error;
    }

    public function esValido(): bool
    {
        return $this === self::Aceptado || $this === self::Observado;
    }
}
