<?php

namespace App\Services\Interfaces;

use App\Exceptions\AccesoDenegadoException;
use App\Models\User;

/**
 * Una condición para poder usar la aplicación. Para agregar otra, crea una
 * clase nueva y regístrala en RepositoryServiceProvider.
 */
interface ReglaAccesoInterface
{
    /** @throws AccesoDenegadoException */
    public function verificar(User $usuario): void;
}
