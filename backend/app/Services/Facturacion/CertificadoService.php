<?php

namespace App\Services\Facturacion;

use InvalidArgumentException;

/**
 * Revisa un certificado .pem: que traiga una clave privada legible y su
 * certificado, de quién es y hasta cuándo vale. Copiado de api-factu.
 */
class CertificadoService
{
    /** Un .pem con cadena completa ronda los 15 KB; 512 KB es más que suficiente. */
    public const TAMANO_MAXIMO_KB = 512;

    /**
     * @return array{rucs: array<int, string>, titular: ?string, vigente_desde: string, vigente_hasta: string, vencido: bool, huella_sha256: string}
     *
     * @throws InvalidArgumentException si el contenido no sirve para firmar.
     */
    public function inspeccionar(string $pem): array
    {
        if ($pem === '') {
            throw new InvalidArgumentException('No se recibió el certificado.');
        }
        if (strlen($pem) > self::TAMANO_MAXIMO_KB * 1024) {
            throw new InvalidArgumentException('El certificado no debe superar los 512 KB.');
        }

        $clave = openssl_pkey_get_private($pem);
        if ($clave === false) {
            throw new InvalidArgumentException(
                'El archivo no contiene una clave privada legible. Debe ser un .pem sin contraseña '
                .'(si tiene un .pfx/.p12, conviértalo con: openssl pkcs12 -in cert.pfx -out cert.pem -nodes).'
            );
        }

        preg_match_all('/-----BEGIN CERTIFICATE-----.+?-----END CERTIFICATE-----/s', $pem, $bloques);
        if ($bloques[0] === []) {
            throw new InvalidArgumentException('El archivo solo trae la clave privada: falta el certificado.');
        }

        foreach ($bloques[0] as $bloque) {
            if (! openssl_x509_check_private_key($bloque, $clave)) {
                continue; // certificados intermedios o raíz de la cadena
            }

            $x509 = openssl_x509_parse($bloque) ?: [];
            $sujeto = $x509['subject'] ?? [];
            $vence = (int) ($x509['validTo_time_t'] ?? 0);

            return [
                'rucs' => $this->rucsDelSujeto($sujeto),
                'titular' => $this->valorSujeto($sujeto, 'O') ?? $this->valorSujeto($sujeto, 'CN'),
                'vigente_desde' => date('Y-m-d', (int) ($x509['validFrom_time_t'] ?? 0)),
                'vigente_hasta' => date('Y-m-d', $vence),
                'vencido' => $vence < now()->getTimestamp(),
                'huella_sha256' => openssl_x509_fingerprint($bloque, 'sha256'),
            ];
        }

        throw new InvalidArgumentException('La clave privada no corresponde a ninguno de los certificados del archivo.');
    }

    /**
     * Cada entidad certificadora pone el RUC en un campo distinto del sujeto.
     *
     * @return array<int, string>
     */
    private function rucsDelSujeto(array $sujeto): array
    {
        $texto = implode(' ', array_map(
            fn ($valor) => is_array($valor) ? implode(' ', $valor) : (string) $valor,
            $sujeto
        ));

        preg_match_all('/(?<!\d)(?:10|15|16|17|20)\d{9}(?!\d)/', $texto, $coincidencias);

        return array_values(array_unique($coincidencias[0]));
    }

    private function valorSujeto(array $sujeto, string $campo): ?string
    {
        $valor = $sujeto[$campo] ?? null;

        return is_array($valor) ? implode(', ', $valor) : $valor;
    }
}
