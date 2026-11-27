<?php

namespace App\Enums;

enum Rol: string
{
    case SuperAdmin = 'superadmin';
    case Dueno = 'dueno';
    case Vendedor = 'vendedor';
}
