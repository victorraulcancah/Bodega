<?php

namespace App\Repositories\Interfaces;

use App\Enums\TipoAbono;
use App\Models\Abono;
use App\Models\Deuda;
use App\Models\Venta;
use Illuminate\Database\Eloquent\Collection;

/** Lo que deben los clientes y lo que debe la bodega. */
interface CuentaRepositoryInterface
{
    /**
     * Ventas fiadas vigentes, de la más antigua a la más nueva, con sus abonos y
     * su cliente. Con [$bloquear] debe ir dentro de una transacción.
     */
    public function fiados(?int $clienteId = null, bool $bloquear = false): Collection;

    /** Deudas vigentes, de la más antigua a la más nueva, con abonos y proveedor. */
    public function deudas(?int $proveedorId = null, bool $bloquear = false): Collection;

    /**
     * Lo fiado o las deudas que ya se pagaron del todo, desde lo último que se
     * abonó, con sus abonos.
     */
    public function saldados(TipoAbono $tipo, int $limite = 100): Collection;

    /** La venta o la deuda de un abono, tomada hasta que termine la transacción. */
    public function documentoDe(Abono $abono): Venta|Deuda;

    public function crearDeuda(array $data): Deuda;

    public function anularDeuda(Deuda $deuda): void;

    public function crearAbono(array $data): Abono;

    public function bloquearAbono(int $id): Abono;

    public function anularAbono(Abono $abono, int $usuarioId): void;

    /** Si ese cobro o pago ya se registró. */
    public function yaAbonado(int $empresaId, string $referencia): bool;
}
