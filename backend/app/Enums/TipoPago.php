<?php

namespace App\Enums;

/** Cómo se comporta un medio de pago. */
enum TipoPago: string
{
    /** Entra a la caja; se indica con cuánto paga y se da vuelto. */
    case Efectivo = 'efectivo';
    /** Yape, Plin, tarjeta, transferencia: no entra a la caja. */
    case Digital = 'digital';
    /** Fiado: se anota quién debe. */
    case Credito = 'credito';
}
