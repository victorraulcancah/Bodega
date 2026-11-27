<?php

namespace App\Services\Interfaces;

use App\Models\ConfiguracionSunat;
use App\Models\Empresa;
use App\Services\Facturacion\DocumentoFirmado;
use App\Services\Facturacion\RespuestaSunat;
use Greenter\Model\DocumentInterface;

/** Todo lo que implica certificado y servicios de SUNAT. */
interface SunatGatewayInterface
{
    public function firmar(DocumentInterface $documento, Empresa $empresa, ConfiguracionSunat $config): DocumentoFirmado;

    /** No lanza excepciones: cualquier fallo se devuelve como respuesta. */
    public function enviar(string $nombreArchivo, string $xml, Empresa $empresa, ConfiguracionSunat $config): RespuestaSunat;
}
