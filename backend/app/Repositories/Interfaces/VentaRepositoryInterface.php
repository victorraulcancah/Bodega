<?php

namespace App\Repositories\Interfaces;

use App\Models\Venta;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface VentaRepositoryInterface
{
    /** @param array{desde?: ?string, hasta?: ?string, medio_pago_id?: ?int} $filtros */
    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator;

    /**
     * Totales de todo lo que cumple los filtros, no solo de la página.
     *
     * @param  array{desde?: ?string, hasta?: ?string, medio_pago_id?: ?int}  $filtros
     * @return array{cantidad: int, total: float, ganancia: float}
     */
    public function resumen(array $filtros): array;

    public function porReferencia(int $empresaId, string $referencia): ?Venta;

    /** El siguiente correlativo de la bodega. Debe llamarse dentro de una transacción. */
    public function siguienteNumero(int $empresaId): int;

    /** @param array<int, array<string, mixed>> $movimientos */
    public function crear(array $data, array $movimientos): Venta;

    public function cargarDetalle(Venta $venta): Venta;

    /** La reserva hasta que termine la transacción y la trae al día. */
    public function bloquear(Venta $venta): Venta;

    public function actualizar(Venta $venta, array $data): Venta;

    /** @param  array<int, array<string, mixed>>  $movimientos */
    public function agregarLineas(Venta $venta, array $movimientos): void;

    /** @param  array<int, int>  $ids  líneas que dejan de ser de la venta */
    public function reemplazarLineas(Venta $venta, array $ids): void;

    public function anotarCambio(Venta $venta, array $data): void;

    /** Si esa corrección ya se guardó. */
    public function yaCambiada(Venta $venta, string $referencia): bool;
}
