<?php

namespace App\Repositories\Implementations;

use App\Models\Movimiento;
use App\Models\Presentacion;
use App\Models\Producto;
use App\Repositories\Interfaces\ProductoRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Collection;

class ProductoRepository implements ProductoRepositoryInterface
{
    private const RELACIONES = ['presentaciones', 'categoria', 'subcategoria', 'marca', 'submarca'];

    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return Producto::query()
            ->where('activo', true)
            ->with(self::RELACIONES)
            ->when($filtros['buscar'] ?? null, function (Builder $q, string $texto) {
                $como = '%'.addcslashes($texto, '%_\\').'%';

                $q->where(fn (Builder $w) => $w
                    ->where('nombre', 'like', $como)
                    ->orWhereHas('marca', fn (Builder $m) => $m->where('nombre', 'like', $como))
                    ->orWhereHas('categoria', fn (Builder $c) => $c->where('nombre', 'like', $como))
                    ->orWhereHas('presentaciones', fn (Builder $p) => $p->where('codigo_barras', $texto)));
            })
            ->orderBy('nombre')
            ->paginate($porPagina)
            ->withQueryString();
    }

    public function cargarDetalle(Producto $producto): Producto
    {
        return $producto->load(self::RELACIONES);
    }

    public function existeNombre(string $nombre, ?int $excepto = null): bool
    {
        return Producto::where('nombre', $nombre)
            ->when($excepto, fn (Builder $q, int $id) => $q->whereKeyNot($id))
            ->exists();
    }

    public function crear(array $data, array $presentaciones): Producto
    {
        $producto = Producto::create($data);
        $producto->presentaciones()->createMany(array_map(
            fn (array $p) => [...$p, 'empresa_id' => $producto->empresa_id],
            $presentaciones,
        ));

        return $producto;
    }

    public function presentacionPorCodigo(string $codigo): ?Presentacion
    {
        return Presentacion::where('codigo_barras', $codigo)->first();
    }

    public function presentacion(int $id): ?Presentacion
    {
        return Presentacion::find($id);
    }

    public function actualizarPresentacion(Presentacion $presentacion, array $data): Presentacion
    {
        $presentacion->update($data);

        return $presentacion;
    }

    public function porIds(array $ids, bool $bloquear): Collection
    {
        return Producto::query()
            ->whereKey($ids)
            // Siempre en el mismo orden: dos ventas a la vez no se traban entre sí.
            ->orderBy('id')
            ->when($bloquear, fn (Builder $q) => $q->lockForUpdate())
            ->with('presentaciones')
            ->get()
            ->keyBy('id');
    }

    public function guardar(Producto $producto): void
    {
        $producto->save();
    }

    public function movimientos(Producto $producto, int $porPagina): LengthAwarePaginator
    {
        return Movimiento::where('producto_id', $producto->id)->latest('id')->paginate($porPagina);
    }

    public function kardex(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return Movimiento::query()
            ->with('producto:id,unidad_base')
            ->when($filtros['producto_id'] ?? null, fn (Builder $q, int|string $id) => $q->where('producto_id', $id))
            ->when($filtros['tipo'] ?? null, fn (Builder $q, string $tipo) => $q->where('tipo', $tipo))
            ->when($filtros['desde'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha', '>=', "{$fecha} 00:00:00"))
            ->when($filtros['hasta'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha', '<=', "{$fecha} 23:59:59"))
            ->latest('id')
            ->paginate($porPagina)
            ->withQueryString();
    }

    public function anotarMovimientos(array $filas): void
    {
        foreach ($filas as $fila) {
            Movimiento::create($fila);
        }
    }

    public function actualizar(Producto $producto, array $data): Producto
    {
        $producto->update($data);

        return $producto;
    }

    public function sincronizarPresentaciones(Producto $producto, array $presentaciones): void
    {
        $quedan = array_filter(array_column($presentaciones, 'id'));
        $producto->presentaciones()->whereNotIn('id', $quedan)->delete();
        // Se vacían primero: dos presentaciones pueden intercambiar sus códigos.
        $producto->presentaciones()->update(['codigo_barras' => null]);

        foreach ($presentaciones as $presentacion) {
            $id = $presentacion['id'] ?? null;
            unset($presentacion['id']);

            if ($id === null) {
                $producto->presentaciones()->create([...$presentacion, 'empresa_id' => $producto->empresa_id]);
            } else {
                $producto->presentaciones()->whereKey($id)->first()->update($presentacion);
            }
        }
    }

    public function tieneMovimientos(Producto $producto): bool
    {
        return Movimiento::where('producto_id', $producto->id)->exists();
    }

    public function ocultar(Producto $producto): void
    {
        // El nombre y los códigos quedan libres para otro producto.
        $marca = " (eliminado {$producto->id})";
        $producto->update([
            'activo' => false,
            'nombre' => mb_substr($producto->nombre, 0, 150 - mb_strlen($marca)).$marca,
        ]);
        $producto->presentaciones()->update(['codigo_barras' => null]);
    }

    public function eliminar(Producto $producto): void
    {
        $producto->delete();
    }

    public function resumenAlmacen(): array
    {
        $fila = Producto::query()
            ->where('activo', true)
            ->toBase()
            ->selectRaw('COUNT(*) productos, COALESCE(SUM(stock <= 0), 0) sin_stock, COALESCE(SUM(stock * costo_promedio), 0) valor')
            ->first();

        return [
            'productos' => (int) $fila->productos,
            'sin_stock' => (int) $fila->sin_stock,
            'valor' => round((float) $fila->valor, 2),
        ];
    }
}
