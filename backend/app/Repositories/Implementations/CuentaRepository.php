<?php

namespace App\Repositories\Implementations;

use App\Enums\TipoAbono;
use App\Enums\TipoPago;
use App\Models\Abono;
use App\Models\Anticipo;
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
            ->with('abonos.movimientoCaja')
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
            ->with(['abonos' => fn ($q) => $q->whereNull('anulado_el')->with('movimientoCaja')])
            ->orderBy('id')
            ->get();
    }

    public function saldados(TipoAbono $tipo, int $limite = 100): Collection
    {
        $cobro = $tipo === TipoAbono::Cobro;
        $tabla = $cobro ? 'ventas' : 'deudas';
        $columna = $cobro ? 'venta_id' : 'deuda_id';
        $monto = $cobro ? 'total' : 'monto';
        $vigentes = fn ($q) => $q->whereNull('anulado_el');

        return ($cobro ? Venta::query()->where('medio_pago_tipo', TipoPago::Credito->value) : Deuda::query())
            ->whereNull('anulada_el')
            ->whereHas('abonos', $vigentes)
            ->whereRaw("{$monto} <= (select coalesce(sum(a.monto), 0) from abonos a where a.{$columna} = {$tabla}.id and a.anulado_el is null) + 0.001")
            ->with(['abonos' => fn ($q) => $q->whereNull('anulado_el')->with('movimientoCaja')])
            ->withMax(['abonos' => $vigentes], 'id')
            ->orderByDesc('abonos_max_id')
            ->limit($limite)
            ->get();
    }

    public function documentoDe(Abono $abono): Venta|Deuda
    {
        $consulta = $abono->tipo === TipoAbono::Cobro
            ? Venta::whereKey($abono->venta_id)
            : Deuda::whereKey($abono->deuda_id);

        return $consulta->lockForUpdate()->firstOrFail();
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

    public function crearAnticipo(array $data): Anticipo
    {
        return Anticipo::create($data);
    }

    public function yaAnticipado(int $empresaId, string $referencia): bool
    {
        return Anticipo::where('empresa_id', $empresaId)->where('referencia_externa', $referencia)->exists();
    }

    public function aFavor(int $clienteId, bool $bloquear = false): float
    {
        $entregado = Anticipo::where('cliente_id', $clienteId)
            ->when($bloquear, fn (Builder $q) => $q->lockForUpdate())
            ->sum('monto');
        $gastado = Abono::where('de_anticipo', true)
            ->whereNull('anulado_el')
            ->whereIn('venta_id', Venta::where('cliente_id', $clienteId)->select('id'))
            ->when($bloquear, fn (Builder $q) => $q->lockForUpdate())
            ->sum('monto');

        return round($entregado - $gastado, 2);
    }

    public function saldosAFavor(): array
    {
        return Anticipo::query()->distinct()->pluck('cliente_id')
            ->mapWithKeys(fn (int $id) => [$id => $this->aFavor($id)])
            ->filter(fn (float $saldo) => $saldo > 0.001)
            ->all();
    }

    public function fiadoDe(int $clienteId): Collection
    {
        return Venta::query()
            ->where('medio_pago_tipo', TipoPago::Credito->value)
            ->whereNull('anulada_el')
            ->where('cliente_id', $clienteId)
            ->with('abonos')
            ->orderBy('id')
            ->get();
    }

    public function anticiposDe(int $clienteId): Collection
    {
        return Anticipo::where('cliente_id', $clienteId)->orderBy('id')->get();
    }

    public function yaAbonado(int $empresaId, string $referencia): bool
    {
        return Abono::where('empresa_id', $empresaId)->where('referencia_externa', $referencia)->exists();
    }
}
