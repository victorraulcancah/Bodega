<?php

namespace App\Enums;

/** Cómo se pide lo suelto: en kilos o litros, en gramos, o por un monto en soles. */
enum ModoSuelto: string
{
    case Medida = 'medida';
    case Chica = 'chica';
    case Monto = 'monto';
}
