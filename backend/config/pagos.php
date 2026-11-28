<?php

/*
 * Con estos medios de pago empieza cada bodega; luego puede crear los suyos.
 * Tipos: efectivo (entra a la caja y da vuelto), digital (no entra a la caja) y
 * credito (fiado: pide quién debe).
 */
return [
    'predeterminados' => [
        'Efectivo' => 'efectivo',
        'Yape' => 'digital',
        'Plin' => 'digital',
        'Fiado' => 'credito',
    ],
];
