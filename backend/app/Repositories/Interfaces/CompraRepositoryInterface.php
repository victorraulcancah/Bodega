<?php

namespace App\Repositories\Interfaces;

use App\Models\Compra;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface CompraRepositoryInterface
{
    /** @param array{desde?: ?string, hasta?: ?string} $filtros */
    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator;

    public function porReferencia(int $empresaId, string $referencia): ?Compra;

    /** @param array<int, array<string, mixed>> $movimientos */
    public function crear(array $data, array $movimientos): Compra;

    /** @param array<int, array<string, mixed>> $movimientos */
    public function agregarLineas(Compra $compra, array $movimientos): void;

    public function cargarDetalle(Compra $compra): Compra;

    /** La reserva hasta que termine la transacción y la trae al día. */
    public function bloquear(Compra $compra): Compra;

    public function actualizar(Compra $compra, array $data): Compra;
}
