<?php

namespace App\Repositories\Implementations;

use App\Models\Compra;
use App\Repositories\Interfaces\CompraRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;

class CompraRepository implements CompraRepositoryInterface
{
    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return Compra::query()
            ->with('lineas.producto:id,unidad_base')
            ->when($filtros['desde'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha', '>=', "{$fecha} 00:00:00"))
            ->when($filtros['hasta'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha', '<=', "{$fecha} 23:59:59"))
            ->latest('id')
            ->paginate($porPagina)
            ->withQueryString();
    }

    public function porReferencia(int $empresaId, string $referencia): ?Compra
    {
        return Compra::where('empresa_id', $empresaId)->where('referencia_externa', $referencia)->first();
    }

    public function crear(array $data, array $movimientos): Compra
    {
        $compra = Compra::create($data);
        $compra->lineas()->createMany($movimientos);

        return $compra;
    }

    public function cargarDetalle(Compra $compra): Compra
    {
        return $compra->load('lineas.producto:id,unidad_base');
    }
}
