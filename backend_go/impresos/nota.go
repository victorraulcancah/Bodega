package impresos

import "app/models"

// Nota es la nota de venta: no es un comprobante de pago. La venta trae sus
// líneas con el producto.
type Nota struct {
	Negocio
	*models.Venta
}

// PDF dibuja la nota de venta en el formato pedido.
func (n Nota) PDF(formato string) ([]byte, error) {
	if formato == A4 {
		return n.a4()
	}

	return rollo(n.ticket)
}

// Lo rebajado en lo que sí se cobró.
func (n Nota) rebaja() float64 {
	total := 0.0
	for _, l := range n.Lineas {
		if !l.Regalo {
			total += l.Descuento
		}
	}

	return total
}

func medida(l models.Movimiento) string {
	if l.Producto == nil {
		return ""
	}

	return models.MedidaDe(l.Producto.UnidadBase).Simbolo
}

func importe(l models.Movimiento) string {
	if l.Regalo {
		return "REGALO"
	}

	return dinero(l.Importe)
}

func (n Nota) direccion() string {
	if c := n.Config; c != nil {
		return c.Direccion + " - " + c.Distrito + ", " + c.Provincia
	}

	return ""
}

func (n Nota) ticket(h *hoja) (float64, error) {
	t := newTicket(h)
	t.normal.tam = 7.5
	t.centrado(n.nombre(), t.normal.a(9).negrita())
	if ruc := opcional(n.Empresa.Ruc); ruc != "" {
		t.centrado("RUC "+ruc, t.normal)
	}
	t.centrado(n.direccion(), t.normal)
	t.separar()
	t.centrado("NOTA DE VENTA", t.normal.negrita())
	t.centrado(n.NumeroCompleto(), t.normal.a(10).negrita())
	t.separar()
	t.parrafo("Fecha: " + fechaHora(n.Fecha))
	if c := opcional(n.Cliente); c != "" {
		t.parrafo("Cliente: " + c)
	}
	t.separar()
	for _, l := range n.Lineas {
		t.parrafo(l.ProductoNombre)
		detalle := cantidad(l.Cantidad) + " x " + l.PresentacionNombre + " a " + dinero(l.Importe/l.Cantidad)
		if l.Suelto {
			detalle = cantidad(l.UnidadesBase) + " " + medida(l)
		}
		t.fila(detalle, importe(l), t.normal)
		if l.Descuento > 0 && !l.Regalo {
			t.fila("Descuento", "- "+dinero(l.Descuento), t.normal)
		}
	}
	t.separar()
	if rebaja := n.rebaja(); rebaja > 0 {
		t.fila("Subtotal", "S/ "+dinero(n.Total+rebaja), t.normal)
		t.fila("Descuento", "- S/ "+dinero(rebaja), t.normal)
	}
	t.total("TOTAL", "S/ "+dinero(n.Total), 9.5)
	t.fila("Pago", n.MedioPagoNombre, t.normal)
	if n.Recibido != nil {
		t.fila("Recibido", "S/ "+dinero(*n.Recibido), t.normal)
		t.fila("Vuelto", "S/ "+dinero(n.Vuelto), t.normal)
	}
	t.separar()
	t.centrado("No es un comprobante de pago.", t.normal)
	if n.AnuladaEl != nil {
		t.aviso("VENTA ANULADA")
	} else {
		t.centrado("¡Gracias por su compra!", t.normal)
	}

	return t.y, nil
}

func (n Nota) a4() ([]byte, error) {
	h := nuevaHoja(anchoA4, altoA4)

	cab := cabecera{
		negocio: n.nombre(), ruc: opcional(n.Empresa.Ruc), rotulo: "Nota de venta",
		numero: n.NumeroCompleto(), tamNum: 18,
	}
	direccion := n.direccion()
	if direccion == "" {
		direccion = opcional(n.Empresa.Direccion)
	}
	if direccion != "" {
		cab.datos = []string{direccion}
	}
	if tel := opcional(n.Empresa.Telefono); tel != "" {
		cab.datos = append(cab.datos, "Teléfono: "+tel)
	}
	y := h.cabecera(cab, margenY)

	cliente := opcional(n.Cliente)
	if cliente == "" {
		cliente = "CLIENTES VARIOS"
	}
	y = h.tarjeta(y, []campo{{"Cliente", cliente, true}}, []campo{{"Fecha", fechaHora(n.Fecha), false}}, nil)

	filas := make([][]celda, len(n.Lineas))
	for i, l := range n.Lineas {
		cuanto := cantidad(l.Cantidad) + " x " + l.PresentacionNombre
		precio := dinero(l.Importe / l.Cantidad)
		if l.Suelto {
			cuanto, precio = cantidad(l.UnidadesBase)+" "+medida(l), ""
		}
		descripcion := celda{texto: l.ProductoNombre}
		if l.Descuento > 0 && !l.Regalo {
			descripcion.nota = "Descuento - " + dinero(l.Descuento)
		}
		filas[i] = []celda{{texto: cuanto}, descripcion, {texto: precio}, {texto: importe(l), fuerte: true}}
	}
	y = h.tabla(y, []columna{
		{titulo: "Cant.", ancho: 0.18}, {titulo: "Descripción"},
		{titulo: "P. unit.", ancho: 0.14, derecha: true}, {titulo: "Importe", ancho: 0.15, derecha: true},
	}, filas)

	var resumen []par2
	if rebaja := n.rebaja(); rebaja > 0 {
		resumen = append(resumen, par2{"Subtotal", "S/ " + dinero(n.Total+rebaja)}, par2{"Descuento", "- S/ " + dinero(rebaja)})
	}
	resumen = append(resumen, par2{"Pago", n.MedioPagoNombre})
	if n.Recibido != nil {
		resumen = append(resumen, par2{"Recibido", "S/ " + dinero(*n.Recibido)}, par2{"Vuelto", "S/ " + dinero(n.Vuelto)})
	}
	y = h.cabe(y+14, float64(len(resumen))*(base.alto()+6)+46)
	y = h.totales(margenX+util*0.58, util*0.42, y, resumen, "TOTAL", "S/ "+dinero(n.Total))
	y = h.centrado(y+16, "No es un comprobante de pago.", base.de(tenue))
	if n.AnuladaEl != nil {
		h.aviso(y, "VENTA ANULADA")
	} else {
		h.centrado(y+14, "¡Gracias por su compra!", base.negrita().de(verde))
	}

	return h.bytes()
}
