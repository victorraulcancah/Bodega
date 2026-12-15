<?php

namespace App\Repositories\Implementations;

use App\Enums\TipoPago;
use App\Models\Abono;
use App\Models\Anticipo;
use App\Models\MedioPago;
use App\Models\Venta;
use App\Repositories\Interfaces\MedioPagoRepositoryInterface;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Collection;

class MedioPagoRepository implements MedioPagoRepositoryInterface
{
    public function asegurarPredeterminados(int $empresaId): void
    {
        if (MedioPago::where('empresa_id', $empresaId)->exists()) {
            return;
        }

        foreach (config('pagos.predeterminados') as $nombre => $tipo) {
            MedioPago::firstOrCreate(['empresa_id' => $empresaId, 'nombre' => $nombre], ['tipo' => $tipo]);
        }
    }

    public function listar(int $empresaId, bool $soloActivos): Collection
    {
        return $this->de($empresaId)
            ->when($soloActivos, fn (Builder $q) => $q->where('activo', true))
            ->orderBy('id')
            ->get();
    }

    public function buscar(int $empresaId, int $id): ?MedioPago
    {
        return $this->de($empresaId)->find($id);
    }

    public function existeNombre(int $empresaId, string $nombre, ?int $excepto = null): bool
    {
        return $this->de($empresaId)
            ->where('nombre', $nombre)
            ->when($excepto, fn (Builder $q, int $id) => $q->whereKeyNot($id))
            ->exists();
    }

    public function hayOtroActivo(MedioPago $medio, TipoPago $tipo): bool
    {
        return $this->de($medio->empresa_id)
            ->where('tipo', $tipo->value)
            ->where('activo', true)
            ->whereKeyNot($medio->id)
            ->exists();
    }

    public function crear(array $data): MedioPago
    {
        return MedioPago::create($data);
    }

    public function actualizar(MedioPago $medio, array $data): MedioPago
    {
        $medio->update($data);

        return $medio;
    }

    public function enUso(MedioPago $medio): bool
    {
        return Venta::where('medio_pago_id', $medio->id)->exists()
            || Abono::where('medio_pago_id', $medio->id)->exists()
            || Anticipo::where('medio_pago_id', $medio->id)->exists();
    }

    public function eliminar(MedioPago $medio): void
    {
        $medio->delete();
    }

    private function de(int $empresaId): Builder
    {
        return MedioPago::query()->where('empresa_id', $empresaId);
    }
}
