<?php

namespace App\Services\Interfaces;

use App\Models\Comprobante;
use App\Models\Empresa;
use App\Models\User;
use App\Models\Venta;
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
     * @param  array<string, mixed>  $data
     */
    public function emitir(User $usuario, array $data): Comprobante;

    /**
     * Emite una nota de crédito o débito sobre una factura o boleta aceptada.
     *
     * @param  array<string, mixed>  $data
     */
    public function emitirNota(User $usuario, array $data): Comprobante;

    /** Reintenta la entrega de un comprobante pendiente o con error. */
    public function enviar(Comprobante $comprobante): Comprobante;

    /**
     * Numera y firma la boleta o factura de una venta, sin enviarla. Va dentro de
     * la transacción de la venta: si no se puede emitir, tampoco se cobra.
     *
     * @param  array<string, mixed>  $data  tipo, cliente y, en lo fiado, vence
     */
    public function registrarDeVenta(User $usuario, Venta $venta, array $data): Comprobante;

    /**
     * Emite y envía el comprobante de una venta ya cobrada. Si ya tiene uno del
     * mismo tipo, devuelve ese.
     *
     * @param  array<string, mixed>  $data
     */
    public function emitirDeVenta(User $usuario, Venta $venta, array $data): Comprobante;

    /**
     * Numera y firma (sin enviar) la nota de crédito que anula el comprobante de
     * una venta. null si no hace falta: no tiene, fue rechazado o ya está anulado.
     */
    public function registrarAnulacion(User $usuario, Venta $venta, string $motivo): ?Comprobante;

    /** Lo envía a SUNAT; si falla queda para reintentar, sin lanzar error. */
    public function intentarEnvio(Comprobante $comprobante): void;

    /**
     * Si la bodega puede emitir y, si no, por qué.
     *
     * @return array{disponible: bool, motivo: ?string, entorno: ?string}
     */
    public function situacion(Empresa $empresa): array;
}
