<?php

/*
 * Todo lo que un rol puede ver o hacer. La clave de cada permiso es
 * "modulo.accion" y los módulos coinciden con los de la app. El dueño de la
 * bodega tiene siempre todos.
 */
return [
    'modulos' => [
        'dashboard' => ['Dashboard', ['ver' => 'Ver el resumen']],
        'ventas' => ['Ventas', [
            'ver' => 'Ver las ventas',
            'crear' => 'Vender y cobrar',
            'rebajar' => 'Cambiar precios al vender',
            'editar' => 'Corregir ventas ya cobradas',
            'descontar' => 'Dar descuentos y regalos',
            'anular' => 'Anular ventas',
        ]],
        'compras' => ['Compras', [
            'ver' => 'Ver las compras',
            'crear' => 'Registrar compras',
            'anular' => 'Anular compras',
        ]],
        'almacen' => ['Almacén', ['ver' => 'Ver el almacén', 'ajustar' => 'Ajustar el stock']],
        'kardex' => ['Kardex', ['ver' => 'Ver los movimientos de cada producto']],
        'lista-de-precios' => ['Lista de precios', ['ver' => 'Ver los precios', 'editar' => 'Cambiar precios']],
        'caja' => ['Caja', [
            'ver' => 'Ver la caja',
            'abrir' => 'Abrir y cerrar la caja',
            'movimientos' => 'Registrar ingresos y egresos',
        ]],
        'metodos-de-pago' => ['Métodos de pago', [
            'ver' => 'Ver los métodos de pago',
            'crear' => 'Crear y cambiar métodos de pago',
        ]],
        'cuentas-por-cobrar' => ['Cuentas por cobrar', [
            'ver' => 'Ver lo que deben',
            'cobrar' => 'Registrar cobros y anticipos',
            'credito' => 'Dar líneas de crédito',
        ]],
        'cuentas-por-pagar' => ['Cuentas por pagar', [
            'ver' => 'Ver lo que se debe',
            'pagar' => 'Registrar deudas y pagos',
        ]],
        'ganancias' => ['Ganancias', ['ver' => 'Ver costos y ganancias']],
        'clientes' => ['Clientes', ['ver' => 'Ver clientes', 'crear' => 'Crear, cambiar y borrar clientes']],
        'proveedores' => ['Proveedores', [
            'ver' => 'Ver proveedores',
            'crear' => 'Crear, cambiar y borrar proveedores',
        ]],
        'productos' => ['Productos', [
            'ver' => 'Ver productos',
            'crear' => 'Crear productos y asignar códigos',
            'editar' => 'Cambiar y eliminar productos',
        ]],
        'comprobantes' => ['Boletas y facturas', [
            'ver' => 'Ver comprobantes',
            'emitir' => 'Emitir boletas, facturas y notas',
        ]],
    ],

    // Lo que puede un empleado al que todavía no se le asignó un rol.
    'sin_rol' => [
        'dashboard.ver', 'ventas.ver', 'ventas.crear', 'productos.ver',
        'comprobantes.ver', 'comprobantes.emitir',
    ],
];
