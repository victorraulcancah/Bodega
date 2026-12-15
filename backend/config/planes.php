<?php

/*
 * Lo que incluye cada plan de alquiler. El superadmin elige uno por bodega.
 *
 * limites: tope por bodega. Productos y usuarios cuentan lo que hay activo;
 *   comprobantes SUNAT (boletas y facturas en producción) y consultas de
 *   DNI/RUC cuentan por mes calendario y se renuevan solos.
 * funciones: lo que el plan trae además de vender y cobrar.
 *   compras  -> compras, proveedores y cuentas por pagar
 *   credito  -> estado de cuenta, anticipos y líneas de crédito
 *
 * Las notas de venta no se limitan, ni las notas de crédito o débito: corregir
 * un comprobante nunca debe quedar bloqueado.
 */
return [
    // Lo que se asigna a una bodega nueva si el panel no indica otro.
    'predeterminado' => 'minimarket',

    'planes' => [
        'basico' => [
            'nombre' => 'Básico',
            'precio' => 30,
            'limites' => ['usuarios' => 2, 'productos' => 500, 'comprobantes_mes' => 100, 'consultas_mes' => 30],
            'funciones' => [],
        ],
        'bodega' => [
            'nombre' => 'Bodega',
            'precio' => 50,
            'limites' => ['usuarios' => 4, 'productos' => 2000, 'comprobantes_mes' => 400, 'consultas_mes' => 100],
            'funciones' => ['compras', 'credito'],
        ],
        'minimarket' => [
            'nombre' => 'Minimarket',
            'precio' => 80,
            'limites' => ['usuarios' => 8, 'productos' => 10000, 'comprobantes_mes' => 1500, 'consultas_mes' => 400],
            'funciones' => ['compras', 'credito'],
        ],
    ],

    // Qué permisos (por módulo) se quitan cuando el plan no trae la función.
    'permisos_por_funcion' => [
        'compras' => ['compras', 'proveedores', 'cuentas-por-pagar'],
    ],

    // Cómo se llama cada límite al avisar que se llegó al tope.
    'nombres' => [
        'usuarios' => 'usuarios',
        'productos' => 'productos',
        'comprobantes_mes' => 'comprobantes electrónicos este mes',
        'consultas_mes' => 'consultas de DNI y RUC este mes',
    ],
];
