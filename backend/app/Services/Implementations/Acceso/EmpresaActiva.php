<?php

namespace App\Services\Implementations\Acceso;

use App\Enums\EstadoEmpresa;
use App\Exceptions\AccesoDenegadoException;
use App\Models\User;
use App\Services\Interfaces\ReglaAccesoInterface;

class EmpresaActiva implements ReglaAccesoInterface
{
    public function verificar(User $usuario): void
    {
        if ($usuario->esSuperAdmin()) {
            return;
        }

        if ($usuario->empresa === null) {
            throw new AccesoDenegadoException('sin_empresa', 'Tu usuario no pertenece a ninguna empresa.');
        }

        if ($usuario->empresa->estado !== EstadoEmpresa::Activa) {
            throw new AccesoDenegadoException('empresa_suspendida', 'Tu empresa está suspendida. Comunícate con el proveedor.');
        }
    }
}
