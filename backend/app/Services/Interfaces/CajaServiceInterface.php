<?php

namespace App\Services\Interfaces;

use App\Enums\TipoCaja;
use App\Models\Caja;
use App\Models\CajaMovimiento;
use App\Models\User;
use App\Models\Venta;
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

    /** Anula un ingreso o egreso del turno abierto. */
    public function anularMovimiento(User $usuario, CajaMovimiento $movimiento): EstadoCaja;

    /**
     * Toma el turno de la bodega hasta que termine la transacción y devuelve la
     * caja abierta, si la hay.
     */
    public function tomarTurno(User $usuario): ?Caja;

    /** Un movimiento que anota el sistema (un cobro, una devolución). */
    public function registrarAutomatico(User $usuario, Caja $caja, TipoCaja $tipo, float $monto, string $motivo): CajaMovimiento;

    /** Deshace [$monto] de un movimiento anotado por el sistema. */
    public function revertirMovimiento(User $usuario, CajaMovimiento $movimiento, float $monto, string $motivo): void;

    /**
     * Saca de la caja una venta que se anula y devuelve lo que hay que cambiarle.
     * Va dentro de una transacción.
     *
     * @return array<string, mixed>
     */
    public function devolverVenta(User $usuario, Venta $venta): array;

    /** Si la venta entró en el turno que está abierto. */
    public function esDelTurno(User $usuario, Venta $venta): bool;

    /**
     * Ajusta la caja por una venta que se va a corregir; se llama antes de
     * cambiarla y dentro de una transacción. [$efectivo] es lo que quedará en
     * efectivo. La venta del turno abierto se ajusta sola; si es de otro, ese
     * turno no se toca y, con [$mover], la diferencia entra o sale del actual.
     */
    public function corregirVenta(User $usuario, Venta $venta, float $efectivo, bool $mover): void;
}
