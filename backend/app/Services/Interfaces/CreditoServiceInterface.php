<?php

namespace App\Services\Interfaces;

use App\Models\Contacto;
use App\Models\User;
use App\Models\Venta;

/** La línea de crédito, los anticipos y el estado de cuenta de un cliente. */
interface CreditoServiceInterface
{
    /** Cubre lo que el cliente debe con lo que tiene a favor. Va dentro de una transacción. */
    public function aplicar(User $usuario, int $clienteId): void;

    /** Devuelve al saldo a favor lo que una venta tomó de él. Va dentro de una transacción. */
    public function liberar(User $usuario, Venta $venta): void;

    /** Falla si con lo ya anotado el cliente pasa su línea de crédito. */
    public function exigirLinea(int $clienteId): void;

    public function fijarLinea(Contacto $cliente, ?float $limite): void;

    /** El cliente deja plata: primero paga lo que debe y el resto queda a su favor. */
    public function anticipar(User $usuario, Contacto $cliente, array $data): void;

    /** Se le devuelve plata de la que tiene a favor. */
    public function devolver(User $usuario, Contacto $cliente, array $data): void;

    /**
     * Cuánto debe o tiene a favor y todos sus movimientos, del más viejo al último.
     *
     * @return array<string, mixed>
     */
    public function estado(Contacto $cliente): array;
}
