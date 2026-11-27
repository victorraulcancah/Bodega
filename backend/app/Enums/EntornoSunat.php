<?php

namespace App\Enums;

enum EntornoSunat: string
{
    /** Pruebas: los comprobantes no tienen validez. */
    case Beta = 'beta';
    case Produccion = 'produccion';
}
