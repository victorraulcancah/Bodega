<?php

namespace App\Services\Implementations\Acceso;

use App\Exceptions\AccesoDenegadoException;
use App\Models\User;
use App\Repositories\Interfaces\SuscripcionRepositoryInterface;
use App\Services\Interfaces\ReglaAccesoInterface;

class SuscripcionVigente implements ReglaAccesoInterface
{
    public function __construct(
        private readonly SuscripcionRepositoryInterface $suscripciones,
    ) {}

    public function verificar(User $usuario): void
    {
        if ($usuario->esSuperAdmin()) {
            return;
        }

        if ($usuario->empresa_id === null || ! $this->suscripciones->tieneVigente($usuario->empresa_id)) {
            throw new AccesoDenegadoException('suscripcion_vencida', 'El alquiler de tu empresa venció. Renuévalo para continuar.');
        }
    }
}
