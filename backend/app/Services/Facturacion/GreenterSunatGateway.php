<?php

namespace App\Services\Facturacion;

use App\Enums\EntornoSunat;
use App\Enums\EstadoSunat;
use App\Models\ConfiguracionSunat;
use App\Models\Empresa;
use App\Services\Interfaces\SunatGatewayInterface;
use DOMDocument;
use Greenter\Model\DocumentInterface;
use Greenter\See;
use Greenter\Ws\Services\SunatEndpoints;
use Illuminate\Support\Facades\Log;
use RuntimeException;
use Throwable;

/** Adaptado de SunatService y SunatController (api-factu). */
class GreenterSunatGateway implements SunatGatewayInterface
{
    public function firmar(DocumentInterface $documento, Empresa $empresa, ConfiguracionSunat $config): DocumentoFirmado
    {
        $see = $this->conexion($empresa, $config);
        $see->setCertificate($config->certificado);

        $xml = $see->getXmlSigned($documento);

        if (! $xml) {
            throw new RuntimeException('No se pudo firmar el comprobante.');
        }

        return new DocumentoFirmado($xml, $this->hash($xml));
    }

    public function enviar(string $nombreArchivo, string $xml, Empresa $empresa, ConfiguracionSunat $config): RespuestaSunat
    {
        try {
            // Para enviar basta la clave SOL; el XML ya va firmado.
            $resultado = $this->conexion($empresa, $config)->sendXmlFile($xml);

            if (! $resultado->isSuccess()) {
                $codigo = (string) $resultado->getError()?->getCode();

                return new RespuestaSunat(
                    $this->esRechazo($codigo) ? EstadoSunat::Rechazado : EstadoSunat::Error,
                    $codigo,
                    (string) $resultado->getError()?->getMessage(),
                );
            }

            // Tener CDR no significa aceptado: manda el código que trae dentro.
            $cdr = $resultado->getCdrResponse();
            $codigo = (string) $cdr?->getCode();
            $notas = $cdr?->getNotes() ?? [];

            $estado = match (true) {
                $this->esRechazo($codigo) => EstadoSunat::Rechazado,
                $codigo === '0' && $notas === [] => EstadoSunat::Aceptado,
                $codigo === '0', (int) $codigo >= 4000 => EstadoSunat::Observado,
                default => EstadoSunat::Error,
            };

            return new RespuestaSunat(
                $estado,
                $codigo,
                (string) $cdr?->getDescription(),
                $notas,
                base64_encode((string) $resultado->getCdrZip()),
            );
        } catch (Throwable $e) {
            Log::error('No se pudo enviar a SUNAT', [
                'empresa_id' => $empresa->id,
                'documento' => $nombreArchivo,
                'error' => $e->getMessage(),
            ]);

            return new RespuestaSunat(EstadoSunat::Error, null, 'No se pudo conectar con SUNAT. Reintenta en unos minutos.');
        }
    }

    private function conexion(Empresa $empresa, ConfiguracionSunat $config): See
    {
        $see = new See;
        $see->setService($config->entorno === EntornoSunat::Produccion
            ? SunatEndpoints::FE_PRODUCCION
            : SunatEndpoints::FE_BETA);
        $see->setClaveSOL($empresa->ruc, $config->usuario_sol, $config->clave_sol);

        return $see;
    }

    /** Códigos 2000-3999: SUNAT rechaza el comprobante. */
    private function esRechazo(string $codigo): bool
    {
        return ctype_digit($codigo) && (int) $codigo >= 2000 && (int) $codigo <= 3999;
    }

    private function hash(string $xml): string
    {
        $documento = new DOMDocument;
        $documento->loadXML($xml);

        return (string) $documento
            ->getElementsByTagNameNS('http://www.w3.org/2000/09/xmldsig#', 'DigestValue')
            ->item(0)?->textContent;
    }
}
