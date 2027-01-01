package impresos

import (
	"fmt"
	"strings"
	"time"

	"app/facturacion"
	"app/models"
)

// Comprobante es lo que hace falta para imprimir una boleta, factura o nota. El
// comprobante trae sus líneas y, si es una nota, el que modifica.
type Comprobante struct {
	Negocio
	*models.Comprobante
	Letras string
	QR     string
}

var nombres = map[string]string{
	facturacion.Factura:     "FACTURA ELECTRÓNICA",
	facturacion.Boleta:      "BOLETA DE VENTA ELECTRÓNICA",
	facturacion.NotaCredito: "NOTA DE CRÉDITO ELECTRÓNICA",
	facturacion.NotaDebito:  "NOTA DE DÉBITO ELECTRÓNICA",
}

var unidades = map[string]string{
	"NIU": "und", "KGM": "kg", "GRM": "g", "LTR": "L", "MLT": "ml", "MTR": "m", "ZZ": "serv",
}

func unidad(codigo string) string {
	if u, ok := unidades[codigo]; ok {
		return u
	}

	return codigo
}

func (c Comprobante) simbolo() string {
	if c.Moneda == "USD" {
		return "US$"
	}

	return "S/"
}

func (c Comprobante) documento() string {
	switch c.ClienteTipoDoc {
	case "6":
		return "RUC"
	case "1":
		return "DNI"
	}

	return ""
}

// Los importes por tipo de operación que no son cero, más el IGV.
func (c Comprobante) resumen() []par2 {
	var filas []par2
	for _, f := range []struct {
		etiqueta string
		monto    float64
	}{
		{"Op. gravadas", c.OpGravadas}, {"Op. exoneradas", c.OpExoneradas},
		{"Op. inafectas", c.OpInafectas}, {"Op. gratuitas", c.OpGratuitas},
	} {
		if f.monto > 0 {
			filas = append(filas, par2{f.etiqueta, c.simbolo() + " " + dinero(f.monto)})
		}
	}

	return append(filas, par2{"IGV 18%", c.simbolo() + " " + dinero(c.Igv)})
}

func (c Comprobante) cuotas(union string) []string {
	if c.Cuotas == nil {
		return nil
	}
	var lineas []string
	for i, cuota := range c.Cuotas.V {
		fecha := cuota.Fecha
		if t, err := time.Parse(time.DateOnly, fecha); err == nil {
			fecha = t.Format("02/01/2006")
		}
		lineas = append(lineas, fmt.Sprintf("Cuota %d: %s %s%s%s", i+1, c.simbolo(), dinero(cuota.Monto), union, fecha))
	}

	return lineas
}

func (c Comprobante) avisos() []string {
	var avisos []string
	if c.Entorno == "beta" {
		avisos = append(avisos, "DOCUMENTO DE PRUEBA - SIN VALOR TRIBUTARIO")
	}
	if c.Estado == facturacion.Rechazado {
		avisos = append(avisos, "RECHAZADO POR SUNAT - SIN VALOR")
	}

	return avisos
}

// PDF dibuja el comprobante en el formato pedido.
func (c Comprobante) PDF(formato string) ([]byte, error) {
	if formato == A4 {
		return c.a4()
	}

	return rollo(c.ticket)
}

func (c Comprobante) ticket(h *hoja) (float64, error) {
	t := newTicket(h)
	t.centrado(c.nombre(), t.normal.a(11).negrita())
	if c.Config.NombreComercial != nil && *c.Config.NombreComercial != "" {
		t.centrado(c.Config.RazonSocial, t.normal)
	}
	t.centrado("RUC "+opcional(c.Empresa.Ruc), t.normal)
	t.centrado(c.Config.Direccion+" - "+c.Config.Distrito+", "+c.Config.Provincia, t.normal)
	t.separar()
	t.centrado(nombres[c.TipoDoc], t.normal.negrita())
	t.centrado(c.NumeroCompleto(), t.normal.a(10).negrita())
	t.separar()
	t.parrafo("Fecha: " + fechaHora(c.FechaEmision))
	t.parrafo("Cliente: " + c.ClienteNombre)
	if c.ClienteNumDoc != "00000000" {
		doc := c.documento()
		if doc == "" {
			doc = "Doc."
		}
		t.parrafo(doc + ": " + c.ClienteNumDoc)
	}
	if d := opcional(c.ClienteDireccion); d != "" {
		t.parrafo("Dirección: " + d)
	}
	if c.Afectado != nil {
		t.parrafo("Modifica: " + c.Afectado.NumeroCompleto())
		t.parrafo("Motivo: " + opcional(c.MotivoDescripcion))
	}
	t.separar()
	for _, d := range c.Detalles {
		t.parrafo(d.Descripcion)
		precio, gratis := d.PrecioUnitario, ""
		if d.ValorGratuito != nil {
			precio, gratis = *d.ValorGratuito, " (gratuito)"
		}
		t.fila(cantidad(d.Cantidad)+" "+unidad(d.Unidad)+" x "+dinero(precio)+gratis, dinero(d.Total), t.normal)
	}
	t.separar()
	for _, f := range c.resumen() {
		t.fila(f.etiqueta, f.valor, t.normal)
	}
	t.total("TOTAL", c.simbolo()+" "+dinero(c.Total), 11)
	t.y += 3
	t.parrafo("SON: " + c.Letras)
	t.parrafo("Forma de pago: " + capital(c.FormaPago))
	for _, cuota := range c.cuotas(" - ") {
		t.parrafo(cuota)
	}
	t.separar()
	if err := h.qr(c.QR, (anchoTicket-85)/2, t.y, 85); err != nil {
		return 0, err
	}
	t.y += 88
	t.centrado("Hash: "+opcional(c.Hash), t.normal)
	t.centrado("Representación impresa de la "+strings.ToLower(nombres[c.TipoDoc]), t.normal)
	for _, aviso := range c.avisos() {
		t.aviso(aviso)
	}

	return t.y, nil
}

func (c Comprobante) a4() ([]byte, error) {
	h := nuevaHoja(anchoA4, altoA4)

	cab := cabecera{
		negocio: c.nombre(), ruc: opcional(c.Empresa.Ruc), rotulo: nombres[c.TipoDoc],
		numero: c.NumeroCompleto(), tamNum: 18,
	}
	if c.Config.NombreComercial != nil && *c.Config.NombreComercial != "" {
		cab.datos, cab.fuerte = []string{c.Config.RazonSocial}, 1
	}
	cab.datos = append(cab.datos, c.Config.Direccion,
		c.Config.Distrito+" - "+c.Config.Provincia+" - "+c.Config.Departamento)
	if tel := opcional(c.Empresa.Telefono); tel != "" {
		cab.datos = append(cab.datos, "Teléfono: "+tel)
	}
	y := h.cabecera(cab, margenY)

	izquierda := []campo{{"Cliente", c.ClienteNombre, true}}
	if c.ClienteNumDoc != "00000000" {
		doc := c.documento()
		if doc == "" {
			doc = "Documento"
		}
		izquierda = append(izquierda, campo{doc, c.ClienteNumDoc, false})
	}
	if d := opcional(c.ClienteDireccion); d != "" {
		izquierda = append(izquierda, campo{"Dirección", d, false})
	}
	moneda := "Soles"
	if c.Moneda == "USD" {
		moneda = "Dólares"
	}
	derecha := []campo{
		{"Emisión", fechaHora(c.FechaEmision), false},
		{"Forma de pago", capital(c.FormaPago) + " - " + moneda, false},
	}
	var notas []string
	if c.Afectado != nil {
		notas = []string{
			"Documento que modifica: " + c.Afectado.NumeroCompleto(),
			"Motivo: " + opcional(c.MotivoCodigo) + " - " + opcional(c.MotivoDescripcion),
		}
	}
	y = h.tarjeta(y, izquierda, derecha, notas)

	conCodigo := false
	for _, d := range c.Detalles {
		conCodigo = conCodigo || opcional(d.Codigo) != ""
	}
	columnas := []columna{{titulo: "Cant.", ancho: 0.09}, {titulo: "Und.", ancho: 0.08}}
	if conCodigo {
		columnas = append(columnas, columna{titulo: "Código", ancho: 0.14})
	}
	columnas = append(columnas, columna{titulo: "Descripción"},
		columna{titulo: "P. unit.", ancho: 0.13, derecha: true}, columna{titulo: "Importe", ancho: 0.14, derecha: true})
	filas := make([][]celda, len(c.Detalles))
	for i, d := range c.Detalles {
		precio, gratis := d.PrecioUnitario, ""
		if d.ValorGratuito != nil {
			precio, gratis = *d.ValorGratuito, " (gratuito)"
		}
		fila := []celda{{texto: cantidad(d.Cantidad)}, {texto: unidad(d.Unidad), tenue: true}}
		if conCodigo {
			fila = append(fila, celda{texto: opcional(d.Codigo), tenue: true})
		}
		filas[i] = append(fila, celda{texto: d.Descripcion + gratis}, celda{texto: dinero(precio)},
			celda{texto: dinero(d.Total), fuerte: true})
	}
	y = h.tabla(y, columnas, filas)

	// A la izquierda, las letras y las cuotas; a la derecha, los totales.
	resumen := c.resumen()
	y = h.cabe(y+14, float64(len(resumen))*(base.alto()+6)+46)
	izq := util*0.58 - 14
	yy := y + h.escribe(margenX, y, izq, "SON", rotulo, "L")
	yy += h.escribe(margenX, yy, izq, c.Letras, base.negrita(), "L")
	for _, cuota := range c.cuotas(" - vence ") {
		yy += h.escribe(margenX, yy, izq, cuota, base, "L")
	}
	y = max(yy, h.totales(margenX+util*0.58, util*0.42, y, resumen, "TOTAL", c.simbolo()+" "+dinero(c.Total)))

	// La tarjeta con el QR.
	y = h.cabe(y+10, 106)
	h.caja(margenX, y, util, 106, 10, fondo, &borde, 1)
	if err := h.qr(c.QR, margenX+14, y+10, 86); err != nil {
		return nil, err
	}
	x, ancho := margenX+118, util-130
	chico := base.a(8.5)
	leyenda := "Representación impresa de la " + strings.ToLower(nombres[c.TipoDoc]) + "."
	hash := "Hash: " + opcional(c.Hash)
	yy = y + (106-h.mide(leyenda, ancho, chico)-h.mide(hash, ancho, chico)-5)/2
	yy += h.escribe(x, yy, ancho, leyenda, chico, "L") + 5
	h.escribe(x, yy, ancho, hash, chico.de(tenue), "L")
	y += 106

	if c.Entorno == "beta" {
		y = h.aviso(y, "DOCUMENTO DE PRUEBA - SIN VALOR TRIBUTARIO")
	}
	if c.Estado == facturacion.Rechazado {
		h.aviso(y, "RECHAZADO POR SUNAT - SIN VALOR")
	} else {
		h.centrado(y+14, "¡Gracias por su compra!", base.negrita().de(verde))
	}

	return h.bytes()
}
