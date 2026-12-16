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

    /**
     * Mete al stock lo que llegó: todo lo que faltaba o, con `lineas`, solo esa
     * parte. Repetirlo con la misma referencia no lo mete dos veces.
     */
    public function recibir(User $usuario, Compra $compra, array $data = []): Compra;

    /** El proveedor no va a traer el resto: se cierra y se ajusta el dinero. */
    public function finalizar(User $usuario, Compra $compra, array $data): Compra;

    /** Le devuelve al proveedor parte de lo que ya había llegado. */
    public function devolver(User $usuario, Compra $compra, array $data): Compra;

    /** El proveedor entregó la plata que estaba debiendo por esta compra. */
    public function reembolso(User $usuario, Compra $compra, array $data): Compra;

    /** Saca del stock lo comprado y borra su deuda. */
    public function anular(User $usuario, Compra $compra, string $motivo): Compra;
}
