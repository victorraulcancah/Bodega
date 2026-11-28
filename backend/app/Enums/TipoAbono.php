<?php

namespace App\Enums;

enum TipoAbono: string
{
    /** Un cliente paga lo fiado. */
    case Cobro = 'cobro';
    /** La bodega paga a un proveedor. */
    case Pago = 'pago';
}
