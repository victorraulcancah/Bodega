<?php

namespace App\Repositories\Implementations;

use App\Enums\TipoMovimiento;
use App\Models\Compra;
use App\Models\Movimiento;
use App\Models\Venta;
use App\Repositories\Interfaces\ReporteRepositoryInterface;
use Illuminate\Database\Eloquent\Builder;

class ReporteRepository implements ReporteRepositoryInterface
{
    public function ventas(string $desde, string $hasta): array
    {
        $fila = $this->vigentes($desde, $hasta)
            ->toBase()
            ->selectRaw('COUNT(*) cantidad, COALESCE(SUM(total), 0) total, COALESCE(SUM(ganancia), 0) ganancia')
            ->first();

        return [
            'cantidad' => (int) $fila->cantidad,
            'total' => (float) $fila->total,
            'ganancia' => (float) $fila->ganancia,
        ];
    }

    public function compras(string $desde, string $hasta): float
    {
        return (float) Compra::query()
            ->whereNull('anulada_el')
            ->whereBetween('fecha', $this->rango($desde, $hasta))
            ->sum('total');
    }

    public function ventasPorDia(string $desde, string $hasta): array
    {
        return $this->vigentes($desde, $hasta)
            ->toBase()
            ->selectRaw('DATE(fecha) dia, SUM(total) total, SUM(ganancia) ganancia')
            ->groupByRaw('DATE(fecha)')
            ->orderByRaw('DATE(fecha)')
            ->get()
            ->map(fn (object $f) => [
                'fecha' => (string) $f->dia,
                'total' => (float) $f->total,
                'ganancia' => (float) $f->ganancia,
            ])
            ->all();
    }

    public function ventasPorProducto(string $desde, string $hasta, string $orden, int $limite): array
    {
        return Movimiento::query()
            ->join('ventas', 'ventas.id', '=', 'movimientos.venta_id')
            ->join('productos', 'productos.id', '=', 'movimientos.producto_id')
            ->where('movimientos.tipo', TipoMovimiento::Venta->value)
            ->whereNull('ventas.anulada_el')
            ->whereNull('movimientos.reemplazado_el')
            ->whereBetween('ventas.fecha', $this->rango($desde, $hasta))
            ->toBase()
            ->selectRaw(
                'movimientos.producto_id, productos.nombre producto, productos.unidad_base, '
                .'SUM(movimientos.unidades_base) unidades, SUM(movimientos.importe) importe, '
                .'COALESCE(SUM(movimientos.ganancia), 0) ganancia',
            )
            ->groupBy('movimientos.producto_id', 'productos.nombre', 'productos.unidad_base')
            ->orderByDesc($orden === 'ganancia' ? 'ganancia' : 'importe')
            ->limit($limite)
            ->get()
            ->map(fn (object $f) => [
                'producto_id' => (int) $f->producto_id,
                'producto' => $f->producto,
                'unidad_base' => $f->unidad_base,
                'unidades' => (float) $f->unidades,
                'importe' => (float) $f->importe,
                'ganancia' => (float) $f->ganancia,
            ])
            ->all();
    }

    private function vigentes(string $desde, string $hasta): Builder
    {
        return Venta::query()->whereNull('anulada_el')->whereBetween('fecha', $this->rango($desde, $hasta));
    }

    /** @return array{string, string} */
    private function rango(string $desde, string $hasta): array
    {
        return ["{$desde} 00:00:00", "{$hasta} 23:59:59"];
    }
}
