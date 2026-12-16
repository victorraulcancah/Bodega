<?php

namespace App\Services\Interfaces;

use App\Models\Comprobante;
use App\Models\Empresa;
use App\Models\Producto;

/** Avisos en vivo. Nunca interrumpen la operación que los provoca. */
interface NotificadorInterface
{
    public function comprobanteActualizado(Comprobante $comprobante): void;

    public function empresaActualizada(Empresa $empresa): void;

    /** Algo se guardó, cambió o borró en ese módulo (`clientes`, `caja`, `productos`…). */
    public function datosActualizados(int $empresaId, string $modulo): void;

    /** @param array<int, Producto> $productos */
    public function stockActualizado(int $empresaId, array $productos): void;
}
