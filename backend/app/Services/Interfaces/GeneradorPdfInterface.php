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
    public function notaDeVenta(Venta $venta, string $formato): string;
}
