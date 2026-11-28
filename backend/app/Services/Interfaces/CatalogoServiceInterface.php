<?php

namespace App\Services\Interfaces;

use App\Enums\TipoClasificacion;
use App\Models\Clasificacion;
use App\Models\Presentacion;
use App\Models\Producto;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Collection;

/** Productos, marcas, categorías y códigos de barras de una bodega. */
interface CatalogoServiceInterface
{
    public function clasificaciones(TipoClasificacion $tipo): Collection;

    /** Crea la marca o categoría; si ya existe con ese nombre, devuelve la que hay. */
    public function crearClasificacion(User $usuario, array $data): Clasificacion;

    public function listar(array $filtros, int $porPagina): LengthAwarePaginator;

    public function detalle(Producto $producto): Producto;

    public function crearProducto(User $usuario, array $data): Producto;

    public function porCodigo(string $codigo): ?Presentacion;

    public function asignarCodigo(Presentacion $presentacion, string $codigo): Producto;

    public function movimientos(Producto $producto, int $porPagina): LengthAwarePaginator;

    public function kardex(array $filtros, int $porPagina): LengthAwarePaginator;

    public function actualizarProducto(Producto $producto, array $data): Producto;

    /** Lo borra; si tiene historial solo lo saca de la venta. */
    public function eliminarProducto(Producto $producto): void;

    public function cambiarPrecio(Presentacion $presentacion, float $precio): Producto;

    /** Deja el stock en lo que se contó, anotando la diferencia en el kardex. */
    public function ajustarStock(User $usuario, Producto $producto, float $contado, string $motivo): Producto;

    /** @return array{productos: int, sin_stock: int, valor: float} */
    public function resumenAlmacen(): array;

    public function renombrarClasificacion(Clasificacion $clasificacion, string $nombre): Clasificacion;

    public function eliminarClasificacion(Clasificacion $clasificacion): void;
}
