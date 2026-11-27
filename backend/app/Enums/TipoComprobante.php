<?php

namespace App\Enums;

/** Catálogo 01 de SUNAT. */
enum TipoComprobante: string
{
    case Factura = '01';
    case Boleta = '03';
    case NotaCredito = '07';
    case NotaDebito = '08';

    public function nombre(): string
    {
        return match ($this) {
            self::Factura => 'FACTURA ELECTRÓNICA',
            self::Boleta => 'BOLETA DE VENTA ELECTRÓNICA',
            self::NotaCredito => 'NOTA DE CRÉDITO ELECTRÓNICA',
            self::NotaDebito => 'NOTA DE DÉBITO ELECTRÓNICA',
        };
    }

    /** Nombre corto que usa la API. */
    public function clave(): string
    {
        return match ($this) {
            self::Factura => 'factura',
            self::Boleta => 'boleta',
            self::NotaCredito => 'nota_credito',
            self::NotaDebito => 'nota_debito',
        };
    }

    public static function desdeClave(string $clave): self
    {
        foreach (self::cases() as $tipo) {
            if ($tipo->clave() === $clave) {
                return $tipo;
            }
        }

        throw new \InvalidArgumentException("Tipo de comprobante desconocido: {$clave}");
    }

    public function esNota(): bool
    {
        return $this === self::NotaCredito || $this === self::NotaDebito;
    }
}
