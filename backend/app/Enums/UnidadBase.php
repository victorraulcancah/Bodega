<?php

namespace App\Enums;

/** La unidad en la que se cuenta el stock: la más pequeña que se vende. */
enum UnidadBase: string
{
    case Unidad = 'unidad';
    case Kilogramo = 'kilogramo';
    case Litro = 'litro';
    case Metro = 'metro';

    public function nombre(): string
    {
        return match ($this) {
            self::Unidad => 'Unidad',
            self::Kilogramo => 'Kilo',
            self::Litro => 'Litro',
            self::Metro => 'Metro',
        };
    }

    public function simbolo(): string
    {
        return match ($this) {
            self::Unidad => 'und',
            self::Kilogramo => 'kg',
            self::Litro => 'L',
            self::Metro => 'm',
        };
    }

    /** Código de unidad para boletas y facturas. */
    public function codigoSunat(): string
    {
        return match ($this) {
            self::Unidad => 'NIU',
            self::Kilogramo => 'KGM',
            self::Litro => 'LTR',
            self::Metro => 'MTR',
        };
    }

    /** Si se puede vender en decimales (1.250 kg). */
    public function fraccionable(): bool
    {
        return $this !== self::Unidad;
    }

    /** @return array{nombre: string, simbolo: string, por_unidad: int} gramos, mililitros o centímetros */
    public function medidaChica(): array
    {
        return match ($this) {
            self::Kilogramo => ['nombre' => 'gramos', 'simbolo' => 'g', 'por_unidad' => 1000],
            self::Litro => ['nombre' => 'mililitros', 'simbolo' => 'ml', 'por_unidad' => 1000],
            self::Metro => ['nombre' => 'centímetros', 'simbolo' => 'cm', 'por_unidad' => 100],
            self::Unidad => ['nombre' => 'unidades', 'simbolo' => 'und', 'por_unidad' => 1],
        };
    }
}
