<?php

namespace App\Services\Interfaces;

use App\Models\Comprobante;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;

interface ComprobanteServiceInterface
{
    /** @param array<string, mixed> $filtros */
    public function listar(array $filtros, int $porPagina): LengthAwarePaginator;

    public function detalle(Comprobante $comprobante): Comprobante;

    /**
     * Emite una factura o boleta: numera, firma, guarda y envía a SUNAT.
     * Si la referencia externa ya existe devuelve ese comprobante.
     *
     * @param array<string, mixed> $data
     */
    public function emitir(User $usuario, array $data): Comprobante;

    /**
     * Emite una nota de crédito o débito sobre una factura o boleta aceptada.
     *
     * @param array<string, mixed> $data
     */
    public function emitirNota(User $usuario, array $data): Comprobante;

    /** Reintenta la entrega de un comprobante pendiente o con error. */
    public function enviar(Comprobante $comprobante): Comprobante;
}
