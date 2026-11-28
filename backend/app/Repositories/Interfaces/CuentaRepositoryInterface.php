<?php

namespace App\Repositories\Interfaces;

use App\Models\Abono;
use App\Models\Deuda;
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

    public function crearDeuda(array $data): Deuda;

    public function anularDeuda(Deuda $deuda): void;

    public function crearAbono(array $data): Abono;

    public function bloquearAbono(int $id): Abono;

    public function anularAbono(Abono $abono, int $usuarioId): void;

    /** Si ese cobro o pago ya se registró. */
    public function yaAbonado(int $empresaId, string $referencia): bool;
}
