<?php

namespace App\Models\Concerns;

use App\Models\Empresa;
use App\Models\Scopes\EmpresaScope;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Facades\Auth;

/**
 * Úsalo en todo modelo con datos de una bodega (productos, ventas, clientes...).
 * Su tabla necesita la columna empresa_id.
 */
trait PerteneceAEmpresa
{
    public static function bootPerteneceAEmpresa(): void
    {
        static::addGlobalScope(new EmpresaScope);

        // El empresa_id sale de la sesión, nunca de lo que envíe el cliente.
        $asignar = function (Model $model): void {
            $usuario = Auth::user();

            if ($usuario !== null && ! $usuario->esSuperAdmin()) {
                $model->setAttribute('empresa_id', $usuario->empresa_id);
            }
        };

        static::creating($asignar);
        static::updating($asignar);
    }

    public function empresa(): BelongsTo
    {
        return $this->belongsTo(Empresa::class);
    }
}
