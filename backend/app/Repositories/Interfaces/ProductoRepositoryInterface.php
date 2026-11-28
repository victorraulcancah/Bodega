<?php

namespace App\Repositories\Interfaces;

use App\Models\Presentacion;
use App\Models\Producto;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Collection;

interface ProductoRepositoryInterface
{
    /** @param array{buscar?: ?string} $filtros */
    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator;

    public function cargarDetalle(Producto $producto): Producto;

    public function existeNombre(string $nombre): bool;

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
}
