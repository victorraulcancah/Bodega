<?php

/*
 * Solo las reglas que usa la API. Lo que falte se muestra en inglés.
 */
return [
    'after_or_equal' => 'El campo :attribute no puede ser anterior a :date.',
    'alpha_num' => 'El campo :attribute solo admite letras y números.',
    'array' => 'El campo :attribute no tiene un formato válido.',
    'before_or_equal' => 'El campo :attribute no puede ser posterior a :date.',
    'date_format' => 'El campo :attribute debe tener el formato AAAA-MM-DD.',
    'file' => 'El campo :attribute debe ser un archivo.',
    'required_if' => 'El campo :attribute es obligatorio.',
    'size' => [
        'string' => 'El campo :attribute debe tener :size caracteres.',
    ],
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
        'razon_social' => 'razón social',
        'ubigeo' => 'ubigeo',
        'departamento' => 'departamento',
        'provincia' => 'provincia',
        'distrito' => 'distrito',
        'usuario_sol' => 'usuario SOL',
        'clave_sol' => 'clave SOL',
        'certificado' => 'certificado',
        'detalles' => 'detalle',
        'cuotas' => 'cuotas',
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
