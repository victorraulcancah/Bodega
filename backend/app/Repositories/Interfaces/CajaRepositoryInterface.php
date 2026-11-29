<?php

namespace App\Repositories\Interfaces;

use App\Models\Caja;
use App\Models\CajaMovimiento;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface CajaRepositoryInterface
{
    /**
     * Toma el turno de la bodega hasta que termine la transacción, para que
     * abrir, cerrar, mover y vender no se crucen.
     */
    public function reservar(int $empresaId): void;

    /** Con [$bloquear] debe llamarse dentro de una transacción. */
    public function abierta(int $empresaId, bool $bloquear = false): ?Caja;

    public function crear(array $data): Caja;

    /** Un turno cualquiera, tomado hasta que termine la transacción. */
    public function bloquear(int $id): ?Caja;

    public function actualizar(Caja $caja, array $data): Caja;

    public function agregarMovimiento(Caja $caja, array $data): CajaMovimiento;

    public function movimientoPorReferencia(int $empresaId, string $referencia): ?CajaMovimiento;

    /**
     * Lo cobrado en ese turno, por medio de pago.
     *
     * @return array<int, array{nombre: string, tipo: string, total: float, cantidad: int}>
     */
    public function cobros(Caja $caja): array;

    /** @return array{ingreso: float, egreso: float} */
    public function totalMovimientos(Caja $caja): array;

    public function cerradas(int $porPagina): LengthAwarePaginator;

    public function cargarDetalle(Caja $caja): Caja;
}
