<?php

namespace App\Services\Interfaces;

use App\Models\Caja;
use App\Models\User;
use App\Services\Caja\EstadoCaja;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface CajaServiceInterface
{
    /** El turno abierto de la bodega, o null si la caja está cerrada. */
    public function actual(User $usuario): ?EstadoCaja;

    public function abrir(User $usuario, array $data): EstadoCaja;

    /** Un ingreso o egreso de efectivo. */
    public function mover(User $usuario, array $data): EstadoCaja;

    /** Cierra con el efectivo contado y guarda la diferencia. */
    public function cerrar(User $usuario, array $data): EstadoCaja;

    public function historial(int $porPagina): LengthAwarePaginator;

    public function estado(Caja $caja): EstadoCaja;
}
