<?php

namespace App\Enums;

enum TipoMovimiento: string
{
    case Compra = 'compra';
    case Venta = 'venta';
    /** Lo vendido que vuelve al anular la venta. */
    case AnulacionVenta = 'anulacion_venta';
    /** Lo comprado que sale al anular la compra. */
    case AnulacionCompra = 'anulacion_compra';
    /** Corrección tras contar: sus unidades llevan signo. */
    case Ajuste = 'ajuste';
    /** Lo vendido que vuelve porque se corrigió la venta. */
    case CorreccionVenta = 'correccion_venta';

    /** Si su importe es dinero de venta, visible para quien vende. */
    public function esDeVenta(): bool
    {
        return $this === self::Venta || $this === self::AnulacionVenta || $this === self::CorreccionVenta;
    }
}
