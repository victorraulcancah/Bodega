<?php

namespace App\Services\Interfaces;

use App\Models\Comprobante;
use App\Models\Venta;

interface GeneradorPdfInterface
{
    public const FORMATOS = ['ticket', 'a4'];

    /** @return string contenido del PDF */
    public function generar(Comprobante $comprobante, string $formato): string;

    /** La nota de venta, que no va a SUNAT. @return string contenido del PDF */
    /** El estado de cuenta de un cliente, en A4. @param array<string, mixed> $estado */
    public function estadoDeCuenta(int $empresaId, array $estado): string;

    public function notaDeVenta(Venta $venta, string $formato): string;
}
