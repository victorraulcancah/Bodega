<?php

namespace App\Repositories\Interfaces;

use App\Enums\EntornoSunat;
use App\Enums\TipoComprobante;
use App\Models\Serie;
use Illuminate\Database\Eloquent\Collection;

interface SerieRepositoryInterface
{
    /** @return Collection<int, Serie> */
    public function listar(int $empresaId, EntornoSunat $entorno): Collection;

    public function asegurarPredeterminadas(int $empresaId, EntornoSunat $entorno): void;

    /**
     * Reserva el siguiente número. Debe llamarse dentro de una transacción: la
     * fila queda bloqueada para que dos ventas no tomen el mismo.
     *
     * @param ?string $serie  una serie concreta; si no, la primera del tipo
     * @param ?string $prefijo "F" o "B", para las notas
     */
    public function tomarSiguiente(int $empresaId, EntornoSunat $entorno, TipoComprobante $tipo, ?string $serie, ?string $prefijo): ?Serie;

    public function ultimoNumeroEmitido(int $empresaId, EntornoSunat $entorno, string $serie): int;

    public function buscar(int $empresaId, EntornoSunat $entorno, string $serie): ?Serie;

    public function guardar(int $empresaId, EntornoSunat $entorno, TipoComprobante $tipo, string $serie, int $ultimoNumero): Serie;
}
