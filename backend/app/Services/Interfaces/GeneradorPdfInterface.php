<?php

namespace App\Services\Interfaces;

use App\Models\Comprobante;

interface GeneradorPdfInterface
{
    public const FORMATOS = ['ticket', 'a4'];

    /** @return string contenido del PDF */
    public function generar(Comprobante $comprobante, string $formato): string;
}
