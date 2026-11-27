<?php

namespace App\Services\Facturacion;

use App\Enums\EstadoSunat;

final readonly class RespuestaSunat
{
    /** @param array<int, string> $notas */
    public function __construct(
        public EstadoSunat $estado,
        public ?string $codigo,
        public string $mensaje,
        public array $notas = [],
        /** Zip de la constancia (CDR) en base64. */
        public ?string $cdr = null,
    ) {}
}
