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

    public function existeNombre(string $nombre): bool
    {
        return Producto::where('nombre', $nombre)->exists();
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
}
