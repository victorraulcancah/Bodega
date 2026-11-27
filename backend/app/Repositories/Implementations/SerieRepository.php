<?php

namespace App\Repositories\Implementations;

use App\Enums\EntornoSunat;
use App\Enums\TipoComprobante;
use App\Models\Comprobante;
use App\Models\Serie;
use App\Repositories\Interfaces\SerieRepositoryInterface;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Collection;

class SerieRepository implements SerieRepositoryInterface
{
    public function listar(int $empresaId, EntornoSunat $entorno): Collection
    {
        return $this->de($empresaId, $entorno)->orderBy('tipo_doc')->orderBy('id')->get();
    }

    public function asegurarPredeterminadas(int $empresaId, EntornoSunat $entorno): void
    {
        foreach (config('facturacion.series') as $tipo => $series) {
            foreach ($series as $serie) {
                Serie::firstOrCreate(
                    ['empresa_id' => $empresaId, 'entorno' => $entorno->value, 'serie' => $serie],
                    ['tipo_doc' => (string) str_pad((string) $tipo, 2, '0', STR_PAD_LEFT)],
                );
            }
        }
    }

    public function tomarSiguiente(int $empresaId, EntornoSunat $entorno, TipoComprobante $tipo, ?string $serie, ?string $prefijo): ?Serie
    {
        $fila = $this->de($empresaId, $entorno)
            ->where('tipo_doc', $tipo->value)
            ->when($serie, fn (Builder $q) => $q->where('serie', $serie))
            ->when($prefijo, fn (Builder $q) => $q->where('serie', 'like', "{$prefijo}%"))
            ->orderBy('id')
            ->lockForUpdate()
            ->first();

        $fila?->increment('ultimo_numero');

        return $fila;
    }

    public function ultimoNumeroEmitido(int $empresaId, EntornoSunat $entorno, string $serie): int
    {
        return (int) Comprobante::where('empresa_id', $empresaId)
            ->where('entorno', $entorno->value)
            ->where('serie', $serie)
            ->max('numero');
    }

    public function buscar(int $empresaId, EntornoSunat $entorno, string $serie): ?Serie
    {
        return $this->de($empresaId, $entorno)->where('serie', $serie)->first();
    }

    public function guardar(int $empresaId, EntornoSunat $entorno, TipoComprobante $tipo, string $serie, int $ultimoNumero): Serie
    {
        return Serie::updateOrCreate(
            ['empresa_id' => $empresaId, 'entorno' => $entorno->value, 'serie' => $serie],
            ['tipo_doc' => $tipo->value, 'ultimo_numero' => $ultimoNumero],
        );
    }

    private function de(int $empresaId, EntornoSunat $entorno): Builder
    {
        return Serie::query()->where('empresa_id', $empresaId)->where('entorno', $entorno->value);
    }
}
