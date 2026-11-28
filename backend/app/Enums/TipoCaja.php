<?php

namespace App\Enums;

/** Dinero que entra o sale de la caja sin ser una venta. */
enum TipoCaja: string
{
    case Ingreso = 'ingreso';
    case Egreso = 'egreso';
}
