<?php

namespace App\Services\Interfaces;

use App\Exceptions\AccesoDenegadoException;
use App\Models\User;

interface VerificadorAccesoInterface
{
    /** @throws AccesoDenegadoException */
    public function verificar(User $usuario): void;
}
