<?php

namespace App\Repositories\Implementations;

use App\Enums\TipoClasificacion;
use App\Models\Clasificacion;
use App\Models\Producto;
use App\Repositories\Interfaces\ClasificacionRepositoryInterface;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Collection;

class ClasificacionRepository implements ClasificacionRepositoryInterface
{
    public function arbol(TipoClasificacion $tipo): Collection
    {
        return Clasificacion::where('tipo', $tipo->value)
            ->whereNull('padre_id')
            ->with('hijas')
            ->orderBy('nombre')
            ->get();
    }

    public function buscar(int $id): ?Clasificacion
    {
        return Clasificacion::find($id);
    }

    public function porNombre(TipoClasificacion $tipo, ?int $padreId, string $nombre): ?Clasificacion
    {
        // La base compara sin distinguir mayúsculas.
        return Clasificacion::where('tipo', $tipo->value)
            ->where('padre_id', $padreId)
            ->where('nombre', $nombre)
            ->first();
    }

    public function crear(array $data): Clasificacion
    {
        return Clasificacion::create($data);
    }

    public function actualizar(Clasificacion $clasificacion, array $data): Clasificacion
    {
        $clasificacion->update($data);

        return $clasificacion;
    }

    public function enUso(Clasificacion $clasificacion): bool
    {
        $ids = [$clasificacion->id, ...$clasificacion->hijas()->pluck('id')->all()];

        return Producto::where(function (Builder $q) use ($ids) {
            foreach (['categoria_id', 'subcategoria_id', 'marca_id', 'submarca_id'] as $columna) {
                $q->orWhereIn($columna, $ids);
            }
        })->exists();
    }

    public function eliminar(Clasificacion $clasificacion): void
    {
        $clasificacion->delete();
    }
}
