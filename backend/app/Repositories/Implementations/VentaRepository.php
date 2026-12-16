<?php

namespace App\Repositories\Implementations;

use App\Models\Empresa;
use App\Models\Venta;
use App\Repositories\Interfaces\VentaRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;

class VentaRepository implements VentaRepositoryInterface
{
    private const DETALLE = [
        'lineas.producto:id,unidad_base', 'comprobantes.notasCredito', 'abonos', 'anuladaPor:id,name',
        'cambios.usuario:id,name',
    ];

    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return $this->filtradas($filtros)
            ->with(self::DETALLE)
            ->latest('id')
            ->paginate($porPagina)
            ->withQueryString();
    }

    public function resumen(array $filtros): array
    {
        $fila = $this->filtradas($filtros)
            // Lo anulado se lista pero no se suma.
            ->whereNull('anulada_el')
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
        return $venta->load(self::DETALLE);
    }

    public function bloquear(Venta $venta): Venta
    {
        return Venta::whereKey($venta->id)->lockForUpdate()->firstOrFail();
    }

    public function actualizar(Venta $venta, array $data): Venta
    {
        $venta->update($data);

        return $venta;
    }

    public function agregarLineas(Venta $venta, array $movimientos): void
    {
        $venta->lineas()->createMany($movimientos);
    }

    public function reemplazarLineas(Venta $venta, array $ids): void
    {
        $venta->lineas()->whereKey($ids)->update(['reemplazado_el' => now()]);
    }

    public function anotarCambio(Venta $venta, array $data): void
    {
        $venta->cambios()->create($data);
    }

    public function yaCambiada(Venta $venta, string $referencia): bool
    {
        return $venta->cambios()->where('referencia_externa', $referencia)->exists();
    }

    private function filtradas(array $filtros): Builder
    {
        return Venta::query()
            ->when($filtros['desde'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha', '>=', "{$fecha} 00:00:00"))
            ->when($filtros['hasta'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha', '<=', "{$fecha} 23:59:59"))
            ->when($filtros['medio_pago_id'] ?? null, fn (Builder $q, int|string $medio) => $q->where('medio_pago_id', $medio))
            ->when($filtros['cliente_id'] ?? null, fn (Builder $q, int|string $cliente) => $q->where('cliente_id', $cliente));
    }
}
