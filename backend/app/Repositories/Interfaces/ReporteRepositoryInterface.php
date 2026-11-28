<?php

namespace App\Repositories\Interfaces;

/** Sumas de lo vendido y comprado. Lo anulado nunca cuenta. */
interface ReporteRepositoryInterface
{
    /** @return array{cantidad: int, total: float, ganancia: float} */
    public function ventas(string $desde, string $hasta): array;

    public function compras(string $desde, string $hasta): float;

    /** Solo los días con ventas. @return array<int, array{fecha: string, total: float, ganancia: float}> */
    public function ventasPorDia(string $desde, string $hasta): array;

    /**
     * Lo vendido de cada producto, de mayor a menor según [$orden].
     *
     * @param  'ganancia'|'importe'  $orden
     * @return array<int, array{producto_id: int, producto: string, unidad_base: string, unidades: float, importe: float, ganancia: float}>
     */
    public function ventasPorProducto(string $desde, string $hasta, string $orden, int $limite): array;
}
