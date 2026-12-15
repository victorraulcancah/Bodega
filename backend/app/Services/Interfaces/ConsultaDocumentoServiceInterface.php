<?php

namespace App\Services\Interfaces;

interface ConsultaDocumentoServiceInterface
{
    /**
     * Los datos públicos de un RUC (11 dígitos) o un DNI (8).
     *
     * @return array{tipo: string, numero: string, nombre: string, nombre_comercial: ?string, direccion: ?string, estado: ?string, condicion: ?string, ubigeo: ?string, departamento: ?string, provincia: ?string, distrito: ?string}
     */
    public function consultar(string $numero): array;
}
