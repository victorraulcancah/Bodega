<?php

namespace App\Repositories\Implementations;

use App\Enums\TipoCaja;
use App\Models\Caja;
use App\Models\CajaMovimiento;
use App\Models\Empresa;
use App\Models\Venta;
use App\Repositories\Interfaces\CajaRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;

class CajaRepository implements CajaRepositoryInterface
{
    public function reservar(int $empresaId): void
    {
        Empresa::whereKey($empresaId)->lockForUpdate()->first();
    }

    public function abierta(int $empresaId, bool $bloquear = false): ?Caja
    {
        return Caja::where('empresa_id', $empresaId)
            ->where('abierta', true)
            ->when($bloquear, fn (Builder $q) => $q->lockForUpdate())
            ->first();
    }

    public function crear(array $data): Caja
    {
        return Caja::create($data);
    }

    public function bloquear(int $id): ?Caja
    {
        return Caja::whereKey($id)->lockForUpdate()->first();
    }

    public function actualizar(Caja $caja, array $data): Caja
    {
        $caja->update($data);

        return $caja;
    }

    public function agregarMovimiento(Caja $caja, array $data): CajaMovimiento
    {
        return $caja->movimientos()->create($data);
    }

    public function movimientoPorReferencia(int $empresaId, string $referencia): ?CajaMovimiento
    {
        return CajaMovimiento::where('empresa_id', $empresaId)->where('referencia_externa', $referencia)->first();
    }

    public function cobros(Caja $caja): array
    {
        return Venta::where('caja_id', $caja->id)
            ->toBase()
            ->selectRaw('medio_pago_nombre nombre, medio_pago_tipo tipo, SUM(total) total, COUNT(*) cantidad')
            ->groupBy('medio_pago_nombre', 'medio_pago_tipo')
            ->orderBy('nombre')
            ->get()
            ->map(fn (object $f) => [
                'nombre' => $f->nombre,
                'tipo' => $f->tipo,
                'total' => (float) $f->total,
                'cantidad' => (int) $f->cantidad,
            ])
            ->all();
    }

    public function totalMovimientos(Caja $caja): array
    {
        $totales = CajaMovimiento::where('caja_id', $caja->id)
            ->whereNull('anulado_el')
            ->toBase()
            ->selectRaw('tipo, SUM(monto) total')
            ->groupBy('tipo')
            ->pluck('total', 'tipo');

        return [
            'ingreso' => (float) ($totales[TipoCaja::Ingreso->value] ?? 0),
            'egreso' => (float) ($totales[TipoCaja::Egreso->value] ?? 0),
        ];
    }

    public function cerradas(int $porPagina): LengthAwarePaginator
    {
        return Caja::whereNull('abierta')
            ->with('cerradaPor:id,name')
            ->latest('id')
            ->paginate($porPagina)
            ->withQueryString();
    }

    public function cargarDetalle(Caja $caja): Caja
    {
        return $caja->load('movimientos.usuario:id,name', 'abiertaPor:id,name', 'cerradaPor:id,name');
    }
}
