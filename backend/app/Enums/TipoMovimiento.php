<?php

namespace App\Enums;

enum TipoMovimiento: string
{
    case Compra = 'compra';
    case Venta = 'venta';
}
