<?php

namespace App\Services\Interfaces;

use App\Models\Compra;
use App\Models\User;
use App\Services\Inventario\ResultadoLinea;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface CompraServiceInterface
{
    public function listar(array $filtros, int $porPagina): LengthAwarePaginator;

    public function detalle(Compra $compra): Compra;

    /**
     * Cómo quedarían el stock y el costo, sin guardar nada.
     *
     * @return array{lineas: array<int, ResultadoLinea>, total: float}
     */
    public function cotizar(array $data): array;

    public function registrar(User $usuario, array $data): Compra;
}
