<?php

namespace App\Services\Facturacion;

final readonly class DocumentoFirmado
{
    public function __construct(
        public string $xml,
        /** Resumen de la firma (DigestValue), va impreso y en el QR. */
        public string $hash,
    ) {}
}
