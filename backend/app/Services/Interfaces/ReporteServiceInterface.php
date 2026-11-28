<?php

namespace App\Services\Interfaces;

use App\Models\User;

interface ReporteServiceInterface
{
    /**
     * Cuánto se vendió y ganó entre dos fechas, por día y por producto.
     *
     * @return array<string, mixed>
     */
    public function ganancias(string $desde, string $hasta): array;

    /**
     * El resumen de hoy. Cada cifra va en null si el rol no puede verla.
     *
     * @return array<string, mixed>
     */
    public function resumen(User $usuario): array;
}
