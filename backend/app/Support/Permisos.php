<?php

namespace App\Support;

/** Lee el catálogo de config/permisos.php. */
class Permisos
{
    /** @return array<int, string> */
    public static function todos(): array
    {
        $claves = [];

        foreach (config('permisos.modulos') as $modulo => [, $acciones]) {
            foreach (array_keys($acciones) as $accion) {
                $claves[] = "{$modulo}.{$accion}";
            }
        }

        return $claves;
    }

    /**
     * Deja solo claves que existen y agrega "ver" a todo módulo en el que se
     * puede hacer algo: no sirve poder vender sin ver las ventas.
     *
     * @param  array<int, string>  $permisos
     * @return array<int, string>
     */
    public static function completar(array $permisos): array
    {
        $elegidos = array_intersect($permisos, self::todos());

        foreach ($elegidos as $clave) {
            $elegidos[] = strtok($clave, '.').'.ver';
        }

        return array_values(array_intersect(self::todos(), $elegidos));
    }

    /** @return array<int, array{modulo: string, nombre: string, acciones: array<int, array{clave: string, nombre: string}>}> */
    public static function catalogo(): array
    {
        $catalogo = [];

        foreach (config('permisos.modulos') as $modulo => [$nombre, $acciones]) {
            $lista = [];

            foreach ($acciones as $accion => $descripcion) {
                $lista[] = ['clave' => "{$modulo}.{$accion}", 'nombre' => $descripcion];
            }

            $catalogo[] = ['modulo' => $modulo, 'nombre' => $nombre, 'acciones' => $lista];
        }

        return $catalogo;
    }
}
