<?php

namespace App\Services\Implementations;

use App\Models\User;
use App\Services\Interfaces\ReglaAccesoInterface;
use App\Services\Interfaces\VerificadorAccesoInterface;

class VerificadorAcceso implements VerificadorAccesoInterface
{
    /** @var array<int, ReglaAccesoInterface> */
    private array $reglas;

    public function __construct(ReglaAccesoInterface ...$reglas)
    {
        $this->reglas = $reglas;
    }

    public function verificar(User $usuario): void
    {
        foreach ($this->reglas as $regla) {
            $regla->verificar($usuario);
        }
    }
}
