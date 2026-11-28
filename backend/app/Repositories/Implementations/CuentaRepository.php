<?php

namespace App\Repositories\Implementations;

use App\Enums\TipoPago;
use App\Models\Abono;
use App\Models\Deuda;
use App\Models\Venta;
use App\Repositories\Interfaces\CuentaRepositoryInterface;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Collection;

class CuentaRepository implements CuentaRepositoryInterface
{
    public function fiados(?int $clienteId = null, bool $bloquear = false): Collection
    {
        return Venta::query()
            ->where('medio_pago_tipo', TipoPago::Credito->value)
            ->whereNull('anulada_el')
            // Solo las que aún deben algo.
            ->whereRaw('total > (select coalesce(sum(a.monto), 0) from abonos a where a.venta_id = ventas.id and a.anulado_el is null) + 0.001')
            ->when($clienteId, fn (Builder $q, int $id) => $q->where('cliente_id', $id))
            ->when($bloquear, fn (Builder $q) => $q->lockForUpdate())
            ->with('abonos')
            ->orderBy('id')
            ->get();
    }

    public function deudas(?int $proveedorId = null, bool $bloquear = false): Collection
    {
        return Deuda::query()
            ->whereNull('anulada_el')
            ->whereRaw('monto > (select coalesce(sum(a.monto), 0) from abonos a where a.deuda_id = deudas.id and a.anulado_el is null) + 0.001')
            ->when($proveedorId, fn (Builder $q, int $id) => $q->where('proveedor_id', $id))
            ->when($bloquear, fn (Builder $q) => $q->lockForUpdate())
            ->with(['abonos' => fn ($q) => $q->whereNull('anulado_el')])
            ->orderBy('id')
            ->get();
    }

    public function crearDeuda(array $data): Deuda
    {
        return Deuda::create($data);
    }

    public function anularDeuda(Deuda $deuda): void
    {
        $deuda->update(['anulada_el' => now()]);
    }

    public function crearAbono(array $data): Abono
    {
        return Abono::create($data);
    }

    public function bloquearAbono(int $id): Abono
    {
        return Abono::whereKey($id)->lockForUpdate()->firstOrFail();
    }

    public function anularAbono(Abono $abono, int $usuarioId): void
    {
        $abono->update(['anulado_el' => now(), 'anulado_por' => $usuarioId]);
    }

    public function yaAbonado(int $empresaId, string $referencia): bool
    {
        return Abono::where('empresa_id', $empresaId)->where('referencia_externa', $referencia)->exists();
    }
}
