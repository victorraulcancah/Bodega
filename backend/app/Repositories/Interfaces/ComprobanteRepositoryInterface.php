<?php

namespace App\Repositories\Interfaces;

use App\Models\Comprobante;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface ComprobanteRepositoryInterface
{
    /** @param array<string, mixed> $filtros tipo, estado, desde, hasta, buscar */
    public function paginar(array $filtros, int $porPagina): LengthAwarePaginator;

    public function buscar(int $id): ?Comprobante;

    public function porReferencia(int $empresaId, string $referencia): ?Comprobante;

    /** La boleta o factura que respalda esa venta; una rechazada no cuenta. */
    public function vigenteDeVenta(int $ventaId): ?Comprobante;

    /**
     * @param  array<string, mixed>  $cabecera
     * @param  array<int, array<string, mixed>>  $lineas
     */
    public function crear(array $cabecera, array $lineas): Comprobante;

    /** @param array<string, mixed> $data */
    public function actualizar(Comprobante $comprobante, array $data): Comprobante;

    /** Suma de las notas de crédito que descuentan de un comprobante (las rechazadas no cuentan). */
    public function totalAcreditado(Comprobante $afectado): float;

    public function cargarDetalle(Comprobante $comprobante): Comprobante;
}
