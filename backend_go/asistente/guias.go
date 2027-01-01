package asistente

// Guia es cómo se hace algo en la app, con los nombres de los botones tal
// como salen en pantalla.
type Guia struct {
	Titulo, Permiso, Modulo string
	Claves, Pasos           []string
	Final, Muestrame        string
}

var guias = []Guia{
	{
		Titulo: "Crear un producto", Permiso: "productos.crear", Modulo: "productos",
		Claves: []string{"crear producto", "creo un producto", "crear un producto", "nuevo producto", "agregar producto", "agrego un producto", "registrar producto"},
		Pasos: []string{
			"Entra a **Productos**.",
			"Toca **Acciones** y luego **Nuevo producto**.",
			"Escribe el nombre. Por ejemplo: Arroz extra 5 kg.",
			"Elige la categoría. Si no está, la creas ahí mismo.",
			"Pon a cuánto lo vendes.",
			"Toca **Guardar producto**.",
		},
		Final:     "Ya lo puedes comprar y vender.",
		Muestrame: "Crear un producto",
	},
	{
		Titulo: "Hacer una venta", Permiso: "ventas.crear", Modulo: "ventas",
		Claves: []string{"venta", "vender", "vendo", "boleta", "factura", "nota de venta"},
		Pasos: []string{
			"Entra a **Ventas** y toca **Acciones**.",
			"Elige **Nueva nota de venta**, **Nueva boleta** o **Nueva factura**.",
			"Escanea los productos o toca **Buscar productos**.",
			"Toca **Cobrar**.",
			"Elige cómo te paga. Si es en efectivo, escribe con cuánto paga y verás el vuelto.",
			"Confirma el cobro.",
		},
		Final: "Baja el stock, entra el dinero y puedes enviar o imprimir el comprobante.",
	},
	{
		Titulo: "Vender fiado", Permiso: "ventas.crear", Modulo: "ventas",
		Claves: []string{"fiado", "vender fiado", "vendo fiado", "fiar", "fio", "venta al credito"},
		Pasos: []string{
			"Arma la venta como siempre y toca **Cobrar**.",
			"En la forma de pago elige **Fiado**.",
			"Elige o escribe quién se lo lleva.",
			"Confirma.",
		},
		Final: "La venta queda en **Cuentas por cobrar** hasta que el cliente te pague.",
	},
	{
		Titulo: "Registrar una compra", Permiso: "compras.crear", Modulo: "compras",
		Claves: []string{"compra", "comprar", "compro", "registrar compra", "registro una compra"},
		Pasos: []string{
			"Entra a **Compras**, toca **Acciones** y luego **Registrar compra**.",
			"Escanea lo que compras o toca **Buscar productos**.",
			"Revisa la cantidad y pon cuánto te costó cada uno.",
			"En **¿Cómo la pagas?** elige Efectivo, Yape u otro de tus métodos.",
			"Si es en efectivo, deja encendido **El dinero sale de la caja** (o apágalo si pagaste de tu bolsillo).",
			"Toca **Confirmar compra**.",
		},
		Final: "El stock sube y, si pagaste con la caja, el dinero se descuenta solo.",
	},
	{
		Titulo: "Comprar al crédito", Permiso: "compras.crear", Modulo: "compras",
		Claves: []string{"comprar al credito", "compra al credito", "compro al credito", "compro fiado", "compra fiada"},
		Pasos: []string{
			"Registra la compra igual: productos, cantidades y costos.",
			"En **¿Cómo la pagas?** elige **Al crédito**.",
			"Elige a qué proveedor se la vas a deber.",
			"Elige en cuántos días le pagas: 7, 15 o 30.",
			"Toca **Confirmar compra**.",
		},
		Final: "La deuda aparece en **Cuentas por pagar**. No sale dinero de tu caja.",
	},
	{
		Titulo: "Pagar una compra con varios métodos", Permiso: "compras.crear", Modulo: "compras",
		Claves: []string{"varios metodos", "pago mixto", "mixto", "dos metodos", "parte en efectivo", "mitad"},
		Pasos: []string{
			"Registra la compra: productos, cantidades y costos.",
			"En **¿Cómo la pagas?** elige el primer método. Por ejemplo: Efectivo.",
			"Toca **Otro método** y elige el segundo. Por ejemplo: Yape, o Al crédito si el resto lo vas a deber.",
			"Escribe cuánto pagas con el primero. El último se llena solo con lo que falta.",
			"Toca **Confirmar compra**.",
		},
		Final: "De la caja sale solo la parte en efectivo. Lo que dejaste al crédito queda en **Cuentas por pagar**.",
	},
	{
		Titulo: "Recibir una compra que llega después", Permiso: "compras.crear", Modulo: "recepcion-de-compras",
		Claves: []string{"recibir", "recibo", "recepcion", "recepcionar", "llego la mercaderia", "llega despues", "llego una parte"},
		Pasos: []string{
			"Al registrar la compra, en **¿Ya llegó la mercadería?** elige **Todavía no**.",
			"Toca **Confirmar compra**. Tu stock no cambia todavía.",
			"Cuando llegue, entra a **Recepción de compras** y toca **Recibir**.",
			"Si llegó todo, deja las cantidades. Si llegó una parte, escribe cuánto vino de cada cosa.",
			"Toca **Confirmar recepción**.",
		},
		Final: "Entra a tu stock solo lo que llegó. El resto queda pendiente.",
	},
	{
		Titulo: "Si el proveedor no trae todo", Permiso: "compras.crear", Modulo: "recepcion-de-compras",
		Claves: []string{"no trae todo", "no trajo", "no trajo todo", "no llego", "incompleta", "incompleto", "cerrar la compra", "finalizar"},
		Pasos: []string{
			"Recibe primero lo que sí llegó.",
			"En **Recepción de compras**, en esa compra, toca **Ya no va a llegar el resto**.",
			"Escribe el motivo y toca **Cerrar la compra**.",
			"Si no se lo habías pagado, lo que le debes baja solo.",
			"Si ya se lo habías pagado, entra a la compra: verás cuánto te tiene que devolver.",
			"Cuando te dé la plata, toca **Ya me devolvió la plata**.",
		},
		Final: "La compra queda cerrada, con tu stock y tu dinero cuadrados.",
	},
	{
		Titulo: "Devolverle mercadería al proveedor", Permiso: "compras.anular", Modulo: "compras",
		Claves: []string{"devolver", "devuelvo", "devolucion", "vencido", "malogrado"},
		Pasos: []string{
			"Entra a **Compras** y abre la compra.",
			"Toca **Devolver al proveedor**.",
			"Escribe cuánto devuelves de cada producto y el motivo.",
			"Toca **Confirmar devolución**.",
		},
		Final: "Sale de tu stock. Si se la debías, baja la deuda; si ya la pagaste, queda anotado que te tiene que devolver la plata.",
	},
	{
		Titulo: "Registrar un proveedor", Permiso: "proveedores.crear", Modulo: "proveedores",
		Claves: []string{"crear proveedor", "crear un proveedor", "creo un proveedor", "registrar proveedor", "registro un proveedor", "registrar un proveedor", "nuevo proveedor", "agregar proveedor"},
		Pasos: []string{
			"Entra a **Proveedores**.",
			"Toca **Acciones** y luego **Nuevo proveedor**.",
			"Escribe su nombre. El DNI o RUC y el teléfono son opcionales.",
			"Toca **Guardar**.",
		},
		Final: "Ya lo puedes elegir cuando registres una compra.",
	},
	{
		Titulo: "Abrir la caja", Permiso: "caja.abrir", Modulo: "caja",
		Claves: []string{"abrir caja", "abrir la caja", "abro la caja", "abro caja", "apertura", "empezar el dia"},
		Pasos: []string{
			"Entra a **Caja**.",
			"Toca **Acciones** y luego **Abrir caja**.",
			"Escribe con cuánto efectivo empiezas el día.",
			"Toca **Abrir caja**.",
		},
		Final: "Desde ese momento, lo que cobres en efectivo se suma a tu caja.",
	},
	{
		Titulo: "Cerrar la caja", Permiso: "caja.abrir", Modulo: "caja",
		Claves: []string{"cerrar caja", "cerrar la caja", "cierro la caja", "cierro caja", "cierre", "cuadrar"},
		Pasos: []string{
			"Entra a **Caja**.",
			"Toca **Acciones** y luego **Cerrar caja**.",
			"Cuenta el efectivo que tienes y escríbelo.",
			"Compara con lo que debería haber. Si no cuadra, deja una observación.",
			"Toca **Cerrar caja**.",
		},
		Final: "El turno queda guardado con lo vendido, lo que salió y si sobró o faltó.",
	},
	{
		Titulo: "Cobrarle a un cliente", Permiso: "cuentas-por-cobrar.cobrar", Modulo: "cuentas-por-cobrar",
		Claves: []string{"cobrarle", "cobro a un cliente", "cobrar a un cliente", "registrar cobro", "registro un cobro", "me pago", "cobrar un fiado", "cobro un fiado", "abono"},
		Pasos: []string{
			"Entra a **Cuentas por cobrar**.",
			"Toca **Acciones** y luego **Registrar cobro**.",
			"Elige al cliente y escribe cuánto te paga. Puede ser una parte.",
			"Elige con qué te paga y guarda.",
		},
		Final: "Su deuda baja. Si pagó en efectivo, el dinero entra a tu caja.",
	},
	{
		Titulo: "Pagarle a un proveedor", Permiso: "cuentas-por-pagar.pagar", Modulo: "cuentas-por-pagar",
		Claves: []string{"pagarle", "pago a un proveedor", "pagar a un proveedor", "le pago", "registrar pago", "registro un pago"},
		Pasos: []string{
			"Entra a **Cuentas por pagar**.",
			"Toca **Acciones** y luego **Registrar pago**.",
			"Elige al proveedor y escribe cuánto le pagas. Puede ser una parte.",
			"Elige con qué le pagas. Si es en efectivo, indica si el dinero sale de la caja.",
			"Guarda el pago.",
		},
		Final: "Lo que le debes baja por ese monto.",
	},
}
