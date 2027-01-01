package impresos

import (
	"time"

	"app/credito"
)

// EstadoDeCuenta es lo que un cliente debe o tiene a favor. Siempre en A4.
type EstadoDeCuenta struct {
	Negocio
	*credito.Estado
	Hoy time.Time
}

// PDF dibuja el estado de cuenta.
func (e EstadoDeCuenta) PDF() ([]byte, error) {
	h := nuevaHoja(anchoA4, altoA4)

	cab := cabecera{negocio: e.nombre(), rotulo: "Estado de cuenta", numero: e.Hoy.Format("02/01/2006"), tamNum: 13}
	direccion := opcional(e.Empresa.Direccion)
	if e.Config != nil && e.Config.Direccion != "" {
		direccion = e.Config.Direccion
	}
	if direccion != "" {
		cab.datos = []string{direccion}
	}
	if tel := opcional(e.Empresa.Telefono); tel != "" {
		cab.datos = append(cab.datos, "Teléfono: "+tel)
	}
	y := h.cabecera(cab, margenY)

	izquierda := []campo{{"Cliente", e.Cliente.Nombre, true}}
	if doc := opcional(e.Cliente.Documento); doc != "" {
		izquierda = append(izquierda, campo{"Documento", doc, false})
	}
	var derecha []campo
	if e.Cliente.LimiteCredito != nil && e.Disponible != nil {
		derecha = []campo{
			{"Línea de crédito", "S/ " + dinero(*e.Cliente.LimiteCredito), false},
			{"Disponible", "S/ " + dinero(*e.Disponible), false},
		}
	}
	y = h.tarjeta(y, izquierda, derecha, nil)

	columnas := []columna{
		{titulo: "Fecha", ancho: 0.17}, {titulo: "Detalle"}, {titulo: "Cargo", ancho: 0.13, derecha: true},
		{titulo: "Abono", ancho: 0.13, derecha: true}, {titulo: "Saldo", ancho: 0.14, derecha: true},
	}
	filas := make([][]celda, len(e.Movimientos))
	for i, m := range e.Movimientos {
		fecha := m.Fecha
		if t, err := time.Parse(time.DateTime, fecha); err == nil {
			fecha = t.Format("02/01/06 15:04")
		}
		var cargo, abono string
		if m.Cargo > 0 {
			cargo = dinero(m.Cargo)
		}
		if m.Abono > 0 {
			abono = dinero(m.Abono)
		}
		filas[i] = []celda{
			{texto: fecha, tenue: true}, {texto: m.Concepto}, {texto: cargo}, {texto: abono},
			{texto: dinero(m.Saldo), fuerte: true},
		}
	}
	y = h.tabla(y, columnas, filas)
	if len(filas) == 0 {
		y = h.centrado(y+7, "Sin movimientos.", base.de(tenue)) + 7
	}

	y = h.cabe(y+14, 46)
	etiqueta, monto := "DEBE", e.Deuda
	if e.AFavor > 0 {
		etiqueta, monto = "A FAVOR", e.AFavor
	}
	h.escribe(margenX, y, util*0.52-6, "Un saldo negativo es dinero a favor del cliente.", base.de(tenue), "L")
	h.totales(margenX+util*0.52, util*0.48, y-6, nil, etiqueta, "S/ "+dinero(monto))

	return h.bytes()
}
