<?php

/*
 * Bodega de prueba para desarrollar la app:
 * php artisan db:seed --class=DemoSeeder
 */
return [
    'dueno' => 'dueno@bodega.test',
    'vendedor' => 'vendedor@bodega.test',
    'password' => env('DEMO_PASSWORD') ?: env('SUPERADMIN_PASSWORD'),
];
