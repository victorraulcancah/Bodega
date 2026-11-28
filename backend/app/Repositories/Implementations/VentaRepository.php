<?php

namespace App\Repositories\Implementations;

use App\Models\Empresa;
use App\Models\Venta;
use App\Repositories\Interfaces\VentaRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;

class VentaRepository implements VentaRepositoryInterface
{
    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->filtradas($filtros)
            ->with(['lineas.producto:id,unidad_base', 'comprobantes'])
            ->latest('id')
            ->paginate($porPagina)
            ->withQueryString();
    }

    public function resumen(array $filtros): array
    {
        $fila = $this->filtradas($filtros)
            ->toBase()
            ->selectRaw('COUNT(*) cantidad, COALESCE(SUM(total), 0) total, COALESCE(SUM(ganancia), 0) ganancia')
            ->first();

        return [
            'cantidad' => (int) $fila->cantidad,
            'total' => (float) $fila->total,
            'ganancia' => (float) $fila->ganancia,
        ];
    }

    public function porReferencia(int $empresaId, string $referencia): ?Venta
    {
        return Venta::where('empresa_id', $empresaId)->where('referencia_externa', $referencia)->first();
    }

    public function siguienteNumero(int $empresaId): int
    {
        // La fila de la empresa hace de turno: dos cajas no toman el mismo número.
        Empresa::whereKey($empresaId)->lockForUpdate()->first();

        // Lectura con bloqueo para ver también lo que otra caja acaba de guardar.
        return (int) Venta::where('empresa_id', $empresaId)
            ->orderByDesc('numero')
            ->lockForUpdate()
            ->value('numero') + 1;
    }

    public function crear(array $data, array $movimientos): Venta
    {
        $venta = Venta::create($data);
        $venta->lineas()->createMany($movimientos);

        return $venta;
    }

    public function cargarDetalle(Venta $venta): Venta
    {
        return $venta->load(['lineas.producto:id,unidad_base', 'comprobantes']);
    }

    private function filtradas(array $filtros): Builder
    {
        return Venta::query()
            ->when($filtros['desde'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha', '>=', "{$fecha} 00:00:00"))
            ->when($filtros['hasta'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha', '<=', "{$fecha} 23:59:59"))
            ->when($filtros['medio_pago_id'] ?? null, fn (Builder $q, int|string $medio) => $q->where('medio_pago_id', $medio));
    }
}
