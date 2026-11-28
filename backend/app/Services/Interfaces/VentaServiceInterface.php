<?php

namespace App\Services\Interfaces;

use App\Models\User;
use App\Models\Venta;
use App\Services\Inventario\ResultadoLinea;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface VentaServiceInterface
{
    public function listar(array $filtros, int $porPagina): LengthAwarePaginator;

    /** @return array{cantidad: int, total: float, ganancia: float} */
    public function resumen(array $filtros): array;

    public function detalle(Venta $venta): Venta;

    /**
     * Cuánto se cobraría y qué saldría del stock, sin guardar nada.
     *
     * @return array{lineas: array<int, ResultadoLinea>, total: float, ganancia: float}
     */
    public function cotizar(User $usuario, array $data): array;

    /** Cobra: descuenta el stock y guarda la nota de venta. Todo o nada. */
    public function registrar(User $usuario, array $data): Venta;

    /**
     * Anula la venta: devuelve el stock y el efectivo, y si tiene comprobante
     * emite su nota de crédito. Repetirlo reintenta la nota si SUNAT la rechazó.
     */
    public function anular(User $usuario, Venta $venta, string $motivo): Venta;
}
