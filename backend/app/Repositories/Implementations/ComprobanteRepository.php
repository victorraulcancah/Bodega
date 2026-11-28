<?php

namespace App\Repositories\Implementations;

use App\Enums\EstadoSunat;
use App\Enums\TipoComprobante;
use App\Models\Comprobante;
use App\Repositories\Interfaces\ComprobanteRepositoryInterface;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;

class ComprobanteRepository implements ComprobanteRepositoryInterface
{
    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator
    {
        return Comprobante::query()
            // El XML y el CDR pesan: no se traen en los listados.
            ->select(array_diff(
                ['id', 'created_at', 'updated_at', ...(new Comprobante)->getFillable()],
                ['xml', 'cdr'],
            ))
            ->with('afectado:id,empresa_id,serie,numero,tipo_doc')
            ->when($filtros['tipo'] ?? null, fn (Builder $q, string $tipo) => $q->where('tipo_doc', TipoComprobante::desdeClave($tipo)->value))
            ->when($filtros['estado'] ?? null, fn (Builder $q, string $estado) => $q->where('estado', $estado))
            ->when($filtros['desde'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha_emision', '>=', "{$fecha} 00:00:00"))
            ->when($filtros['hasta'] ?? null, fn (Builder $q, string $fecha) => $q->where('fecha_emision', '<=', "{$fecha} 23:59:59"))
            ->when($filtros['buscar'] ?? null, fn (Builder $q, string $texto) => $q->where(fn (Builder $w) => $w
                ->where('cliente_nombre', 'like', "%{$texto}%")
                ->orWhere('cliente_num_doc', 'like', "%{$texto}%")
                ->orWhereRaw("CONCAT(serie, '-', numero) like ?", ["%{$texto}%"])))
            ->latest('id')
            ->paginate($porPagina)
            ->withQueryString();
    }

    public function buscar(int $id): ?Comprobante
    {
        return Comprobante::find($id);
    }

    public function porReferencia(int $empresaId, string $referencia): ?Comprobante
    {
        return Comprobante::where('empresa_id', $empresaId)->where('referencia_externa', $referencia)->first();
    }

    public function vigenteDeVenta(int $ventaId): ?Comprobante
    {
        return Comprobante::where('venta_id', $ventaId)
            ->where('estado', '!=', EstadoSunat::Rechazado->value)
            ->latest('id')
            ->first();
    }

    public function crear(array $cabecera, array $lineas): Comprobante
    {
        $comprobante = Comprobante::create($cabecera);
        $comprobante->detalles()->createMany($lineas);

        return $comprobante;
    }

    public function actualizar(Comprobante $comprobante, array $data): Comprobante
    {
        $comprobante->update($data);

        return $comprobante;
    }

    public function totalAcreditado(Comprobante $afectado): float
    {
        return (float) Comprobante::where('afectado_id', $afectado->id)
            ->where('tipo_doc', TipoComprobante::NotaCredito->value)
            ->where('estado', '!=', EstadoSunat::Rechazado->value)
            ->sum('total');
    }

    public function cargarDetalle(Comprobante $comprobante): Comprobante
    {
        return $comprobante->load('detalles', 'afectado');
    }
}
