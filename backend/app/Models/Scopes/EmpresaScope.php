<?php

namespace App\Models\Scopes;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Scope;
use Illuminate\Support\Facades\Auth;

/**
 * Limita las consultas a la empresa del usuario que inició sesión.
 * Sin sesión (consola, seeders) y para el superadministrador no filtra.
 */
class EmpresaScope implements Scope
{
    public function apply(Builder $builder, Model $model): void
    {
        $usuario = Auth::user();

        if ($usuario === null || $usuario->esSuperAdmin()) {
            return;
        }

        // Un usuario sin empresa no debe ver nada.
        if ($usuario->empresa_id === null) {
            $builder->whereRaw('1 = 0');

            return;
        }

        $builder->where($model->qualifyColumn('empresa_id'), $usuario->empresa_id);
    }
}
