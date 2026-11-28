<?php

namespace App\Repositories\Interfaces;

use App\Models\Presentacion;
use App\Models\Producto;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Collection;

interface ProductoRepositoryInterface
{
    /** Los que siguen en venta. @param array{buscar?: ?string} $filtros */
    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator;

    public function cargarDetalle(Producto $producto): Producto;

    public function existeNombre(string $nombre, ?int $excepto = null): bool;

    /** @param array<int, array<string, mixed>> $presentaciones */
    public function crear(array $data, array $presentaciones): Producto;

    /** La presentación que tiene ese código de barras. */
    public function presentacionPorCodigo(string $codigo): ?Presentacion;

    public function presentacion(int $id): ?Presentacion;

    public function actualizarPresentacion(Presentacion $presentacion, array $data): Presentacion;

    /**
     * Productos con sus presentaciones, indexados por id. Con [$bloquear] quedan
     * reservados hasta que termine la transacción.
     *
     * @param  array<int, int>  $ids
     */
    public function porIds(array $ids, bool $bloquear): Collection;

    public function guardar(Producto $producto): void;

    public function movimientos(Producto $producto, int $porPagina): LengthAwarePaginator;

    /** El kardex de toda la bodega. @param array{producto_id?: ?int, tipo?: ?string, desde?: ?string, hasta?: ?string} $filtros */
    public function kardex(array $filtros, int $porPagina): LengthAwarePaginator;

    /** @param array<int, array<string, mixed>> $filas */
    public function anotarMovimientos(array $filas): void;

    public function actualizar(Producto $producto, array $data): Producto;

    /**
     * Deja las presentaciones como se indican: cambia las que traen `id`, crea
     * las nuevas y borra las que ya no vienen.
     *
     * @param  array<int, array<string, mixed>>  $presentaciones
     */
    public function sincronizarPresentaciones(Producto $producto, array $presentaciones): void;

    public function tieneMovimientos(Producto $producto): bool;

    /** Lo deja fuera de la venta conservando su historial. */
    public function ocultar(Producto $producto): void;

    public function eliminar(Producto $producto): void;

    /** @return array{productos: int, sin_stock: int, valor: float} */
    public function resumenAlmacen(): array;
}
