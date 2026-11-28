<?php

namespace App\Services\Caja;

use App\Models\Caja;

/** Un turno de caja con sus cuentas. */
final class EstadoCaja
{
    /** @param array<int, array{nombre: string, tipo: string, total: float, cantidad: int}> $cobros */
    public function __construct(
        public readonly Caja $caja,
        public readonly array $cobros,
        public readonly float $ingresos,
        public readonly float $egresos,
        /** El efectivo que debería haber. */
        public readonly float $esperado,
    ) {}
}
