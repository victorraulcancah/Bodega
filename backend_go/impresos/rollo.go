package impresos

// Las piezas del ticket de 80 mm: negro, sin colores.

type ticket struct {
	h      *hoja
	y      float64
	x      float64
	ancho  float64
	normal texto
}

const margenTicket = 8.0

func newTicket(h *hoja) *ticket {
	return &ticket{h, margenTicket, margenTicket, anchoTicket - 2*margenTicket, texto{tam: 8, color: negro}}
}

func (t *ticket) centrado(s string, estilo texto) {
	t.y += t.h.escribe(t.x, t.y, t.ancho, s, estilo, "C")
}

func (t *ticket) parrafo(s string) {
	t.y += t.h.escribe(t.x, t.y, t.ancho, s, t.normal, "L")
}

// Una etiqueta a la izquierda y su importe a la derecha.
func (t *ticket) fila(etiqueta, valor string, estilo texto) {
	t.h.usar(estilo)
	der := min(t.h.GetStringWidth(t.h.traducir(valor))+2, t.ancho*0.6)
	a := t.h.escribe(t.x, t.y+1, t.ancho-der-4, etiqueta, estilo, "L")
	b := t.h.escribe(t.x+t.ancho-der, t.y+1, der, valor, estilo, "R")
	t.y += max(a, b) + 2
}

func (t *ticket) separar() {
	t.y += 6
	t.h.linea(t.x, t.y, t.x+t.ancho, negro, 0.75, true)
	t.y += 6
}

// El total, entre dos líneas.
func (t *ticket) total(etiqueta, valor string, tam float64) {
	t.y += 1
	t.h.linea(t.x, t.y, t.x+t.ancho, negro, 1.5, false)
	t.y += 3
	t.fila(etiqueta, valor, t.normal.a(tam).negrita())
	t.y += 2
	t.h.linea(t.x, t.y, t.x+t.ancho, negro, 1.5, false)
	t.y += 1
}

func (t *ticket) aviso(mensaje string) {
	estilo := t.normal.negrita()
	t.y += 4
	alto := t.h.mide(mensaje, t.ancho-6, estilo) + 6
	t.h.caja(t.x, t.y, t.ancho, alto, 0, blanco, &negro, 1)
	t.h.escribe(t.x+3, t.y+3, t.ancho-6, mensaje, estilo, "C")
	t.y += alto
}
