<?php

namespace App\Services\Interfaces;

use App\Enums\TipoAbono;
use App\Models\Abono;
use App\Models\Deuda;
use App\Models\User;

/** Cuentas por cobrar y por pagar. */
interface CuentaServiceInterface
{
    /**
     * Las cuentas con saldo, por persona: cobros mira lo fiado y pagos las
     * deudas con proveedores.
     *
     * @return array{total: float, cuentas: array<int, array<string, mixed>>}
     */
    public function pendientes(TipoAbono $tipo): array;

    /**
     * Abona a una persona: el monto se reparte desde su cuenta más antigua.
     * Repetir la misma referencia no abona dos veces.
     */
    public function abonar(User $usuario, TipoAbono $tipo, array $data): void;

    public function anularAbono(User $usuario, Abono $abono): void;

    /** Una deuda anotada a mano. */
    public function nuevaDeuda(User $usuario, array $data): Deuda;

    public function anularDeuda(Deuda $deuda): void;
}
