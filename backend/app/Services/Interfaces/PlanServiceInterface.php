<?php

namespace App\Services\Interfaces;

use App\Models\Empresa;

interface PlanServiceInterface
{
    /**
     * Lo que la bodega ha usado: usuarios y productos activos, y lo gastado este
     * mes (comprobantes electrónicos y consultas de DNI/RUC).
     *
     * @return array{usuarios: int, productos: int, comprobantes_mes: int, consultas_mes: int}
     */
    public function uso(Empresa $empresa): array;

    /**
     * El plan de la bodega con sus topes y lo usado.
     *
     * @return array{codigo: string, nombre: string, precio: int|float, funciones: array<int, string>, limites: array<string, int>, uso: array<string, int>}
     */
    public function resumen(Empresa $empresa): array;

    /** El aviso si ya se llegó al tope de [clave]; null si todavía hay lugar. */
    public function tope(Empresa $empresa, string $clave): ?string;

    /**
     * Lanza AccesoDenegadoException (codigo "limite_plan") si ya se llegó al tope.
     *
     * @param  'usuarios'|'productos'|'comprobantes_mes'|'consultas_mes'  $clave
     */
    public function exigir(Empresa $empresa, string $clave): void;

    /** Anota una consulta de DNI/RUC hecha por la bodega este mes. */
    public function registrarConsulta(Empresa $empresa): void;
}
