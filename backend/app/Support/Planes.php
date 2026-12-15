<?php

namespace App\Support;

use App\Models\Empresa;

/** Lee el catálogo de config/planes.php. */
class Planes
{
    /** @return array<int, string> */
    public static function codigos(): array
    {
        return array_keys(config('planes.planes'));
    }

    /** @return array{nombre: string, precio: int|float, limites: array<string, int>, funciones: array<int, string>} */
    public static function de(Empresa $empresa): array
    {
        $planes = config('planes.planes');

        return $planes[$empresa->plan] ?? $planes[config('planes.predeterminado')];
    }

    public static function tiene(Empresa $empresa, string $funcion): bool
    {
        return in_array($funcion, self::de($empresa)['funciones'], true);
    }

    public static function limite(Empresa $empresa, string $clave): int
    {
        return self::de($empresa)['limites'][$clave];
    }

    /**
     * Quita los permisos de los módulos que el plan no trae.
     *
     * @param  array<int, string>  $permisos
     * @return array<int, string>
     */
    public static function filtrar(Empresa $empresa, array $permisos): array
    {
        $quitar = [];

        foreach (config('planes.permisos_por_funcion') as $funcion => $modulos) {
            if (! self::tiene($empresa, $funcion)) {
                array_push($quitar, ...$modulos);
            }
        }

        return $quitar === [] ? $permisos : array_values(array_filter(
            $permisos,
            fn (string $clave) => ! in_array(strtok($clave, '.'), $quitar, true),
        ));
    }
}
