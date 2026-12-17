<?php

namespace App\Support;

/**
 * Cómo se hace cada cosa en la app, con los nombres de los botones tal como
 * salen en pantalla. Es lo que contesta el asistente a un "¿cómo…?".
 */
final class GuiasDeUso
{
    /**
     * @return array<int, array{titulo: string, permiso: string, modulo: string, claves: string[], pasos: string[], final: string, muestrame?: string}>
     */
    public static function todas(): array
    {
        return [
            [
                'titulo' => 'Crear un producto',
                'permiso' => 'productos.crear',
                'modulo' => 'productos',
                'claves' => ['crear producto', 'creo un producto', 'crear un producto', 'nuevo producto', 'agregar producto', 'agrego un producto', 'registrar producto'],
                'pasos' => [
                    'Entra a **Productos**.',
                    'Toca **Acciones** y luego **Nuevo producto**.',
                    'Escribe el nombre. Por ejemplo: Arroz extra 5 kg.',
                    'Elige la categoría. Si no está, la creas ahí mismo.',
                    'Pon a cuánto lo vendes.',
                    'Toca **Guardar producto**.',
                ],
                'final' => 'Ya lo puedes comprar y vender.',
                // La guía que la app sabe mostrar tocando la pantalla.
                'muestrame' => 'Crear un producto',
            ],
            [
                'titulo' => 'Hacer una venta',
                'permiso' => 'ventas.crear',
                'modulo' => 'ventas',
                'claves' => ['venta', 'vender', 'vendo', 'boleta', 'factura', 'nota de venta'],
                'pasos' => [
                    'Entra a **Ventas** y toca **Acciones**.',
                    'Elige **Nueva nota de venta**, **Nueva boleta** o **Nueva factura**.',
                    'Escanea los productos o toca **Buscar productos**.',
                    'Toca **Cobrar**.',
                    'Elige cómo te paga. Si es en efectivo, escribe con cuánto paga y verás el vuelto.',
                    'Confirma el cobro.',
                ],
                'final' => 'Baja el stock, entra el dinero y puedes enviar o imprimir el comprobante.',
            ],
            [
                'titulo' => 'Vender fiado',
                'permiso' => 'ventas.crear',
                'modulo' => 'ventas',
                'claves' => ['fiado', 'vender fiado', 'vendo fiado', 'fiar', 'fio', 'venta al credito'],
                'pasos' => [
                    'Arma la venta como siempre y toca **Cobrar**.',
                    'En la forma de pago elige **Fiado**.',
                    'Elige o escribe quién se lo lleva.',
                    'Confirma.',
                ],
                'final' => 'La venta queda en **Cuentas por cobrar** hasta que el cliente te pague.',
            ],
            [
                'titulo' => 'Registrar una compra',
                'permiso' => 'compras.crear',
                'modulo' => 'compras',
                'claves' => ['compra', 'comprar', 'compro', 'registrar compra', 'registro una compra'],
                'pasos' => [
                    'Entra a **Compras**, toca **Acciones** y luego **Registrar compra**.',
                    'Escanea lo que compras o toca **Buscar productos**.',
                    'Revisa la cantidad y pon cuánto te costó cada uno.',
                    'En **¿Cómo la pagas?** elige Efectivo, Yape u otro de tus métodos.',
                    'Si es en efectivo, deja encendido **El dinero sale de la caja** (o apágalo si pagaste de tu bolsillo).',
                    'Toca **Confirmar compra**.',
                ],
                'final' => 'El stock sube y, si pagaste con la caja, el dinero se descuenta solo.',
            ],
            [
                'titulo' => 'Comprar al crédito',
                'permiso' => 'compras.crear',
                'modulo' => 'compras',
                'claves' => ['comprar al credito', 'compra al credito', 'compro al credito', 'compro fiado', 'compra fiada'],
                'pasos' => [
                    'Registra la compra igual: productos, cantidades y costos.',
                    'En **¿Cómo la pagas?** elige **Al crédito**.',
                    'Elige a qué proveedor se la vas a deber.',
                    'Elige en cuántos días le pagas: 7, 15 o 30.',
                    'Toca **Confirmar compra**.',
                ],
                'final' => 'La deuda aparece en **Cuentas por pagar**. No sale dinero de tu caja.',
            ],
            [
                'titulo' => 'Pagar una compra con varios métodos',
                'permiso' => 'compras.crear',
                'modulo' => 'compras',
                'claves' => ['varios metodos', 'pago mixto', 'mixto', 'dos metodos', 'parte en efectivo', 'mitad'],
                'pasos' => [
                    'Registra la compra: productos, cantidades y costos.',
                    'En **¿Cómo la pagas?** elige el primer método. Por ejemplo: Efectivo.',
                    'Toca **Otro método** y elige el segundo. Por ejemplo: Yape, o Al crédito si el resto lo vas a deber.',
                    'Escribe cuánto pagas con el primero. El último se llena solo con lo que falta.',
                    'Toca **Confirmar compra**.',
                ],
                'final' => 'De la caja sale solo la parte en efectivo. Lo que dejaste al crédito queda en **Cuentas por pagar**.',
            ],
            [
                'titulo' => 'Recibir una compra que llega después',
                'permiso' => 'compras.crear',
                'modulo' => 'recepcion-de-compras',
                'claves' => ['recibir', 'recibo', 'recepcion', 'recepcionar', 'llego la mercaderia', 'llega despues', 'llego una parte'],
                'pasos' => [
                    'Al registrar la compra, en **¿Ya llegó la mercadería?** elige **Todavía no**.',
                    'Toca **Confirmar compra**. Tu stock no cambia todavía.',
                    'Cuando llegue, entra a **Recepción de compras** y toca **Recibir**.',
                    'Si llegó todo, deja las cantidades. Si llegó una parte, escribe cuánto vino de cada cosa.',
                    'Toca **Confirmar recepción**.',
                ],
                'final' => 'Entra a tu stock solo lo que llegó. El resto queda pendiente.',
            ],
            [
                'titulo' => 'Si el proveedor no trae todo',
                'permiso' => 'compras.crear',
                'modulo' => 'recepcion-de-compras',
                'claves' => ['no trae todo', 'no trajo', 'no trajo todo', 'no llego', 'incompleta', 'incompleto', 'cerrar la compra', 'finalizar'],
                'pasos' => [
                    'Recibe primero lo que sí llegó.',
                    'En **Recepción de compras**, en esa compra, toca **Ya no va a llegar el resto**.',
                    'Escribe el motivo y toca **Cerrar la compra**.',
                    'Si no se lo habías pagado, lo que le debes baja solo.',
                    'Si ya se lo habías pagado, entra a la compra: verás cuánto te tiene que devolver.',
                    'Cuando te dé la plata, toca **Ya me devolvió la plata**.',
                ],
                'final' => 'La compra queda cerrada, con tu stock y tu dinero cuadrados.',
            ],
            [
                'titulo' => 'Devolverle mercadería al proveedor',
                'permiso' => 'compras.anular',
                'modulo' => 'compras',
                'claves' => ['devolver', 'devuelvo', 'devolucion', 'vencido', 'malogrado'],
                'pasos' => [
                    'Entra a **Compras** y abre la compra.',
                    'Toca **Devolver al proveedor**.',
                    'Escribe cuánto devuelves de cada producto y el motivo.',
                    'Toca **Confirmar devolución**.',
                ],
                'final' => 'Sale de tu stock. Si se la debías, baja la deuda; si ya la pagaste, queda anotado que te tiene que devolver la plata.',
            ],
            [
                'titulo' => 'Registrar un proveedor',
                'permiso' => 'proveedores.crear',
                'modulo' => 'proveedores',
                'claves' => ['crear proveedor', 'crear un proveedor', 'creo un proveedor', 'registrar proveedor', 'registro un proveedor', 'registrar un proveedor', 'nuevo proveedor', 'agregar proveedor'],
                'pasos' => [
                    'Entra a **Proveedores**.',
                    'Toca **Acciones** y luego **Nuevo proveedor**.',
                    'Escribe su nombre. El DNI o RUC y el teléfono son opcionales.',
                    'Toca **Guardar**.',
                ],
                'final' => 'Ya lo puedes elegir cuando registres una compra.',
            ],
            [
                'titulo' => 'Abrir la caja',
                'permiso' => 'caja.abrir',
                'modulo' => 'caja',
                'claves' => ['abrir caja', 'abrir la caja', 'abro la caja', 'abro caja', 'apertura', 'empezar el dia'],
                'pasos' => [
                    'Entra a **Caja**.',
                    'Toca **Acciones** y luego **Abrir caja**.',
                    'Escribe con cuánto efectivo empiezas el día.',
                    'Toca **Abrir caja**.',
                ],
                'final' => 'Desde ese momento, lo que cobres en efectivo se suma a tu caja.',
            ],
            [
                'titulo' => 'Cerrar la caja',
                'permiso' => 'caja.abrir',
                'modulo' => 'caja',
                'claves' => ['cerrar caja', 'cerrar la caja', 'cierro la caja', 'cierro caja', 'cierre', 'cuadrar'],
                'pasos' => [
                    'Entra a **Caja**.',
                    'Toca **Acciones** y luego **Cerrar caja**.',
                    'Cuenta el efectivo que tienes y escríbelo.',
                    'Compara con lo que debería haber. Si no cuadra, deja una observación.',
                    'Toca **Cerrar caja**.',
                ],
                'final' => 'El turno queda guardado con lo vendido, lo que salió y si sobró o faltó.',
            ],
            [
                'titulo' => 'Cobrarle a un cliente',
                'permiso' => 'cuentas-por-cobrar.cobrar',
                'modulo' => 'cuentas-por-cobrar',
                'claves' => ['cobrarle', 'cobro a un cliente', 'cobrar a un cliente', 'registrar cobro', 'registro un cobro', 'me pago', 'cobrar un fiado', 'cobro un fiado', 'abono'],
                'pasos' => [
                    'Entra a **Cuentas por cobrar**.',
                    'Toca **Acciones** y luego **Registrar cobro**.',
                    'Elige al cliente y escribe cuánto te paga. Puede ser una parte.',
                    'Elige con qué te paga y guarda.',
                ],
                'final' => 'Su deuda baja. Si pagó en efectivo, el dinero entra a tu caja.',
            ],
            [
                'titulo' => 'Pagarle a un proveedor',
                'permiso' => 'cuentas-por-pagar.pagar',
                'modulo' => 'cuentas-por-pagar',
                'claves' => ['pagarle', 'pago a un proveedor', 'pagar a un proveedor', 'le pago', 'registrar pago', 'registro un pago'],
                'pasos' => [
                    'Entra a **Cuentas por pagar**.',
                    'Toca **Acciones** y luego **Registrar pago**.',
                    'Elige al proveedor y escribe cuánto le pagas. Puede ser una parte.',
                    'Elige con qué le pagas. Si es en efectivo, indica si el dinero sale de la caja.',
                    'Guarda el pago.',
                ],
                'final' => 'Lo que le debes baja por ese monto.',
            ],
        ];
    }
}
