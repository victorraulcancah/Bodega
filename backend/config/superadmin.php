<?php

/*
 * Cuenta del dueño de la plataforma. La crea: php artisan db:seed
 */
return [
    'nombre' => env('SUPERADMIN_NAME', 'Super Admin'),
    'email' => env('SUPERADMIN_EMAIL'),
    'password' => env('SUPERADMIN_PASSWORD'),
];
