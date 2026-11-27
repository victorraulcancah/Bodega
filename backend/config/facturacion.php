<?php

return [
    'igv' => 0.18,

    /* Desde este importe una boleta debe identificar al cliente. */
    'boleta_exige_cliente_desde' => 700,

    /* Series que se crean al configurar la facturación de una empresa. */
    'series' => [
        '01' => ['F001'],
        '03' => ['B001'],
        '07' => ['FC01', 'BC01'],
        '08' => ['FD01', 'BD01'],
    ],

    /* Catálogo 07: operaciones gratuitas (no se cobran). */
    'afectaciones_gratuitas' => ['11', '12', '13', '14', '15', '16', '21', '31', '32', '33', '34', '35', '36', '37'],

    /* Catálogo 09: motivos de nota de crédito. */
    'motivos_credito' => [
        '01' => 'Anulación de la operación',
        '02' => 'Anulación por error en el RUC',
        '03' => 'Corrección por error en la descripción',
        '04' => 'Descuento global',
        '05' => 'Descuento por ítem',
        '06' => 'Devolución total',
        '07' => 'Devolución por ítem',
        '08' => 'Bonificación',
        '09' => 'Disminución en el valor',
        '10' => 'Otros conceptos',
    ],

    /* Catálogo 10: motivos de nota de débito. */
    'motivos_debito' => [
        '01' => 'Intereses por mora',
        '02' => 'Aumento en el valor',
        '03' => 'Penalidades u otros conceptos',
    ],
];
