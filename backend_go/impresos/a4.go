package impresos

import "strings"

// Las piezas comunes de las hojas A4: el mismo verde de la app.

type cabecera struct {
	negocio string
	datos   []string // debajo del nombre; el primero puede ir en negrita
	fuerte  int      // cuántos de los datos van en negrita
	ruc     string
	rotulo  string
	numero  string
	tamNum  float64
}

var (
	base   = texto{tam: 9.5, color: tinta}
	rotulo = texto{tam: 7.5, fuerte: true, color: verde}
)

func (h *hoja) cabecera(c cabecera, y float64) float64 {
	const relleno = 14.0
	interior := util - 2*relleno
	izq := interior*0.6 - 14
	der := interior * 0.4
	negocio := texto{tam: 18, fuerte: true, color: blanco}
	dato := base.de(blanco)

	altoIzq := h.mide(c.negocio, izq, negocio) + 3
	for i, d := range c.datos {
		t := dato
		if i < c.fuerte {
			t = t.negrita()
		}
		altoIzq += h.mide(d, izq, t)
	}
	numero := texto{tam: c.tamNum, fuerte: true, color: oscuro}
	altoDer := 20.0 + h.mide(c.numero, der-20, numero)
	if c.ruc != "" {
		altoDer += base.a(11).alto() + 5
	}
	altoDer += h.mide(strings.ToUpper(c.rotulo), der-20, rotulo)
	alto := max(altoIzq, altoDer) + 2*relleno

	h.caja(margenX, y, util, alto, 12, verde, nil, 0)
	x, yy := margenX+relleno, y+relleno
	yy += h.escribe(x, yy, izq, c.negocio, negocio, "L") + 3
	for i, d := range c.datos {
		t := dato
		if i < c.fuerte {
			t = t.negrita()
		}
		yy += h.escribe(x, yy, izq, d, t, "L")
	}

	x = margenX + relleno + interior*0.6
	h.caja(x, y+relleno, der, altoDer, 9, blanco, nil, 0)
	yy = y + relleno + 10
	if c.ruc != "" {
		yy += h.escribe(x+10, yy, der-20, "RUC "+c.ruc, base.a(11).negrita().de(oscuro), "C") + 5
	}
	yy += h.escribe(x+10, yy, der-20, strings.ToUpper(c.rotulo), rotulo, "C")
	h.escribe(x+10, yy, der-20, c.numero, numero, "C")

	return y + alto
}

// Un rótulo chico y su dato debajo.
type campo struct {
	rotulo, dato string
	fuerte       bool
}

func (h *hoja) altoCampos(campos []campo, ancho float64) float64 {
	alto := 0.0
	for _, c := range campos {
		t := base
		t.fuerte = c.fuerte
		alto += rotulo.alto() + 1 + h.mide(c.dato, ancho, t) + 5
	}

	return alto
}

func (h *hoja) campos(campos []campo, x, y, ancho float64) {
	for _, c := range campos {
		t := base
		t.fuerte = c.fuerte
		y += h.escribe(x, y, ancho, strings.ToUpper(c.rotulo), rotulo, "L") + 1
		y += h.escribe(x, y, ancho, c.dato, t, "L") + 5
	}
}

// La tarjeta del cliente: dos columnas y, abajo, las líneas que hagan falta.
func (h *hoja) tarjeta(y float64, izquierda, derecha []campo, notas []string) float64 {
	y += 10
	interior := util - 24
	izq, der := interior*0.66-10, interior*0.34
	columnas := max(h.altoCampos(izquierda, izq), h.altoCampos(derecha, der))
	alto := columnas + 20
	for _, n := range notas {
		alto += h.mide(n, interior, base)
	}
	h.caja(margenX, y, util, alto, 10, fondo, &borde, 1)
	h.campos(izquierda, margenX+12, y+10, izq)
	h.campos(derecha, margenX+12+interior*0.66, y+10, der)
	yy := y + 10 + columnas
	for _, n := range notas {
		yy += h.escribe(margenX+12, yy, interior, n, base, "L")
	}

	return y + alto
}

type columna struct {
	titulo  string
	ancho   float64 // parte del total; 0 reparte lo que sobra
	derecha bool
}

type celda struct {
	texto  string
	nota   string // segunda línea, chica y tenue
	fuerte bool
	tenue  bool
}

// La tabla repite su encabezado al cambiar de página.
func (h *hoja) tabla(y float64, columnas []columna, filas [][]celda) float64 {
	y += 12
	libre := util
	sinAncho := 0
	for _, c := range columnas {
		libre -= c.ancho * util
		if c.ancho == 0 {
			sinAncho++
		}
	}
	anchos := make([]float64, len(columnas))
	for i, c := range columnas {
		anchos[i] = c.ancho * util
		if c.ancho == 0 {
			anchos[i] = libre / float64(sinAncho)
		}
	}
	alinear := func(c columna) string {
		if c.derecha {
			return "R"
		}

		return "L"
	}
	titulo := texto{tam: 8, fuerte: true, color: blanco}
	encabezar := func(y float64) float64 {
		alto := titulo.alto() + 14
		h.caja(margenX, y, util, alto, 0, oscuro, nil, 0)
		x := margenX
		for i, c := range columnas {
			h.escribe(x+6, y+7, anchos[i]-12, strings.ToUpper(c.titulo), titulo, alinear(c))
			x += anchos[i]
		}

		return y + alto
	}
	estilo := func(c celda) texto {
		t := base
		t.fuerte = c.fuerte
		if c.tenue {
			t = t.de(tenue)
		}

		return t
	}
	chica := base.a(8).de(tenue)

	y = encabezar(y)
	for n, fila := range filas {
		alto := base.alto()
		for i, c := range fila {
			alto = max(alto, h.mide(c.texto, anchos[i]-12, estilo(c))+h.mide(c.nota, anchos[i]-12, chica))
		}
		alto += 14
		if y+alto > altoA4-margenY {
			h.AddPage()
			y = encabezar(margenY)
		}
		if n%2 == 1 {
			h.caja(margenX, y, util, alto, 0, par, nil, 0)
		}
		x := margenX
		for i, c := range fila {
			usado := h.escribe(x+6, y+7, anchos[i]-12, c.texto, estilo(c), alinear(columnas[i]))
			h.escribe(x+6, y+7+usado, anchos[i]-12, c.nota, chica, alinear(columnas[i]))
			x += anchos[i]
		}
		y += alto
		h.linea(margenX, y, margenX+util, raya, 1, false)
	}

	return y
}

// cabe pasa de página si lo que viene no entra.
func (h *hoja) cabe(y, alto float64) float64 {
	if y+alto > altoA4-margenY {
		h.AddPage()

		return margenY
	}

	return y
}

type par2 struct{ etiqueta, valor string }

// A la derecha, los importes y el total en grande.
func (h *hoja) totales(x, ancho, y float64, filas []par2, etiqueta, total string) float64 {
	for _, f := range filas {
		a := h.escribe(x+10, y+3, ancho*0.45, f.etiqueta, base.de(tenue), "L")
		b := h.escribe(x+ancho*0.45+10, y+3, ancho*0.55-20, f.valor, base, "R")
		y += max(a, b) + 6
	}
	grande := texto{tam: 14, fuerte: true, color: blanco}
	y += 6
	alto := grande.alto() + 18
	h.caja(x, y, ancho, alto, 9, verde, nil, 0)
	h.escribe(x+10, y+9, ancho-20, etiqueta, grande, "L")
	h.escribe(x+10, y+9, ancho-20, total, grande, "R")

	return y + alto
}

func (h *hoja) aviso(y float64, mensaje string) float64 {
	t := texto{tam: 9.5, fuerte: true, color: rojo}
	y = h.cabe(y+10, t.alto()+14)
	alto := h.mide(mensaje, util-14, t) + 14
	h.caja(margenX, y, util, alto, 9, rosado, &rojo, 1.5)
	h.escribe(margenX+7, y+7, util-14, mensaje, t, "C")

	return y + alto
}

func (h *hoja) centrado(y float64, mensaje string, t texto) float64 {
	y = h.cabe(y, h.mide(mensaje, util, t))

	return y + h.escribe(margenX, y, util, mensaje, t, "C")
}
