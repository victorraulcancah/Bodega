<?php

namespace App\Support;

/** Los distritos del Perú con su código de ubigeo (INEI). */
final class Ubigeos
{
    /** @var array<string, array{codigo: string, distrito: string, provincia: string, departamento: string}>|null */
    private static ?array $porCodigo = null;

    /** @return array<int, array{codigo: string, distrito: string, provincia: string, departamento: string}> */
    public static function todos(): array
    {
        return array_values(self::porCodigo());
    }

    /** @return array{codigo: string, distrito: string, provincia: string, departamento: string}|null */
    public static function de(?string $codigo): ?array
    {
        return self::porCodigo()[(string) $codigo] ?? null;
    }

    private static function porCodigo(): array
    {
        return self::$porCodigo ??= array_column(
            json_decode(file_get_contents(database_path('data/ubigeos.json')), true),
            null,
            'codigo',
        );
    }
}