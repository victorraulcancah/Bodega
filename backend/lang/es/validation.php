<?php

/*
 * Solo las reglas que usa la API. Lo que falte se muestra en inglés.
 */
return [
    'array' => 'El campo :attribute no tiene un formato válido.',
    'digits' => 'El campo :attribute debe tener :digits dígitos.',
    'email' => 'El campo :attribute debe ser un correo válido.',
    'enum' => 'El valor de :attribute no es válido.',
    'in' => 'El valor de :attribute no es válido.',
    'integer' => 'El campo :attribute debe ser un número entero.',
    'max' => [
        'numeric' => 'El campo :attribute no puede ser mayor que :max.',
        'string' => 'El campo :attribute no puede tener más de :max caracteres.',
    ],
    'min' => [
        'numeric' => 'El campo :attribute debe ser al menos :min.',
        'string' => 'El campo :attribute debe tener al menos :min caracteres.',
    ],
    'numeric' => 'El campo :attribute debe ser un número.',
    'required' => 'El campo :attribute es obligatorio.',
    'string' => 'El campo :attribute debe ser texto.',
    'unique' => 'El :attribute ya está registrado.',

    'attributes' => [
        'nombre' => 'nombre',
        'ruc' => 'RUC',
        'telefono' => 'teléfono',
        'direccion' => 'dirección',
        'email' => 'correo',
        'password' => 'contraseña',
        'dueno.name' => 'nombre del dueño',
        'dueno.email' => 'correo del dueño',
        'dueno.password' => 'contraseña del dueño',
        'suscripcion.meses' => 'meses',
        'suscripcion.monto' => 'monto',
        'suscripcion.observacion' => 'observación',
        'meses' => 'meses',
        'monto' => 'monto',
        'observacion' => 'observación',
    ],
];
