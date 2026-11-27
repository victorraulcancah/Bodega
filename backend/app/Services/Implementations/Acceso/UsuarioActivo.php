<?php

namespace App\Services\Implementations\Acceso;

use App\Exceptions\AccesoDenegadoException;
use App\Models\User;
use App\Services\Interfaces\ReglaAccesoInterface;

class UsuarioActivo implements ReglaAccesoInterface
{
    public function verificar(User $usuario): void
    {
        if (! $usuario->activo) {
            throw new AccesoDenegadoException('usuario_inactivo', 'Tu usuario está desactivado.');
        }
    }
}
