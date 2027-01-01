// Package impresos dibuja los PDF: la boleta o factura, la nota de venta y el
// estado de cuenta. Todas las medidas van en puntos.
package impresos

import (
	"bytes"
	"strconv"
	"strings"
	"time"

	"github.com/go-pdf/fpdf"
	"github.com/skip2/go-qrcode"

	"app/models"
)

// Formatos en los que se imprime.
const (
	Ticket = "ticket" // rollo de 80 mm
	A4     = "a4"
)

// Negocio es lo que encabeza cada documento.
type Negocio struct {
	Empresa *models.Empresa
	// Con datos de SUNAT salen el nombre comercial y la dirección; puede faltar.
	Config *models.ConfiguracionSunat
}

func (n Negocio) nombre() string {
	if c := n.Config; c != nil {
		if c.NombreComercial != nil && *c.NombreComercial != "" {
			return *c.NombreComercial
		}

		return c.RazonSocial
	}

	return n.Empresa.Nombre
}

const (
	anchoTicket = 226.77
	anchoA4     = 595.28
	altoA4      = 841.89
	margenX     = 28.0
	margenY     = 26.0
	util        = anchoA4 - 2*margenX
)

type color [3]int

var (
	negro  = color{0, 0, 0}
	blanco = color{255, 255, 255}
	tinta  = color{16, 35, 28}
	tenue  = color{91, 115, 106}
	verde  = color{4, 120, 87}
	oscuro = color{6, 78, 59}
	borde  = color{201, 231, 218}
	fondo  = color{242, 251, 247}
	raya   = color{220, 239, 230}
	par    = color{246, 252, 249}
	rojo   = color{185, 28, 28}
	rosado = color{254, 242, 242}
)

// Las fuentes propias del PDF solo conocen los caracteres de cp1252.
var sinEquivalente = strings.NewReplacer("−", "-", "→", "->", "≤", "<=", "≥", ">=", "\t", " ", "\r", "")

type texto struct {
	tam    float64
	fuerte bool
	color  color
}

func (t texto) alto() float64 { return t.tam * 1.3 }

func (t texto) negrita() texto { t.fuerte = true; return t }

func (t texto) de(c color) texto { t.color = c; return t }

func (t texto) a(tam float64) texto { t.tam = tam; return t }

type hoja struct {
	*fpdf.Fpdf
	traducir func(string) string
}

func nuevaHoja(ancho, alto float64) *hoja {
	f := fpdf.NewCustom(&fpdf.InitType{OrientationStr: "P", UnitStr: "pt", Size: fpdf.SizeType{Wd: ancho, Ht: alto}})
	f.SetMargins(0, 0, 0)
	f.SetCellMargin(0)
	f.SetAutoPageBreak(false, 0)
	f.AddPage()

	return &hoja{f, f.UnicodeTranslatorFromDescriptor("")}
}

func (h *hoja) usar(t texto) {
	estilo := ""
	if t.fuerte {
		estilo = "B"
	}
	h.SetFont("Helvetica", estilo, t.tam)
	h.SetTextColor(t.color[0], t.color[1], t.color[2])
}

// lineas parte s al ancho dado; lo que devuelve ya está en la codificación de la
// fuente.
func (h *hoja) lineas(s string, ancho float64, t texto) []string {
	if s == "" {
		return nil
	}
	h.usar(t)
	var salida []string
	for _, parrafo := range strings.Split(sinEquivalente.Replace(s), "\n") {
		partes := h.SplitLines([]byte(h.traducir(parrafo)), ancho)
		if len(partes) == 0 {
			salida = append(salida, "")
		}
		for _, p := range partes {
			salida = append(salida, string(p))
		}
	}

	return salida
}

func (h *hoja) mide(s string, ancho float64, t texto) float64 {
	return float64(len(h.lineas(s, ancho, t))) * t.alto()
}

// escribe pone s con su esquina en (x, y), alineado "L", "C" o "R", y devuelve
// cuánto ocupó.
func (h *hoja) escribe(x, y, ancho float64, s string, t texto, alinear string) float64 {
	lineas := h.lineas(s, ancho, t)
	for i, linea := range lineas {
		h.SetXY(x, y+float64(i)*t.alto())
		h.CellFormat(ancho, t.alto(), linea, "", 0, alinear+"M", false, 0, "")
	}

	return float64(len(lineas)) * t.alto()
}

func (h *hoja) caja(x, y, ancho, alto, radio float64, relleno color, contorno *color, grosor float64) {
	h.SetFillColor(relleno[0], relleno[1], relleno[2])
	estilo := "F"
	if contorno != nil {
		h.SetDrawColor(contorno[0], contorno[1], contorno[2])
		h.SetLineWidth(grosor)
		estilo = "FD"
	}
	if radio > 0 {
		h.RoundedRect(x, y, ancho, alto, radio, "1234", estilo)
	} else {
		h.Rect(x, y, ancho, alto, estilo)
	}
}

func (h *hoja) linea(x1, y, x2 float64, c color, grosor float64, guiones bool) {
	h.SetDrawColor(c[0], c[1], c[2])
	h.SetLineWidth(grosor)
	if guiones {
		h.SetDashPattern([]float64{3, 2}, 0)
	}
	h.Line(x1, y, x2, y)
	h.SetDashPattern([]float64{}, 0)
}

// qr se dibuja con rectángulos: sale nítido a cualquier tamaño.
func (h *hoja) qr(contenido string, x, y, lado float64) error {
	codigo, err := qrcode.New(contenido, qrcode.Medium)
	if err != nil {
		return err
	}
	codigo.DisableBorder = true
	puntos := codigo.Bitmap()
	paso := lado / float64(len(puntos))
	h.SetFillColor(0, 0, 0)
	for fila, columnas := range puntos {
		for columna, lleno := range columnas {
			if lleno {
				// Un pelo más grande para que no queden rendijas entre módulos.
				h.Rect(x+float64(columna)*paso, y+float64(fila)*paso, paso+0.05, paso+0.05, "F")
			}
		}
	}

	return nil
}

func (h *hoja) bytes() ([]byte, error) {
	var salida bytes.Buffer
	err := h.Output(&salida)

	return salida.Bytes(), err
}

// El rollo no tiene páginas: se dibuja una vez para medirlo y otra a esa medida.
func rollo(dibujar func(*hoja) (float64, error)) ([]byte, error) {
	alto, err := dibujar(nuevaHoja(anchoTicket, 3000))
	if err != nil {
		return nil, err
	}
	h := nuevaHoja(anchoTicket, alto+12)
	if _, err := dibujar(h); err != nil {
		return nil, err
	}

	return h.bytes()
}

// dinero es como number_format con dos decimales: 1,234.50.
func dinero(n float64) string {
	s := strconv.FormatFloat(n, 'f', 2, 64)
	signo := ""
	if strings.HasPrefix(s, "-") {
		signo, s = "-", s[1:]
	}
	entero, decimales, _ := strings.Cut(s, ".")
	for i := len(entero) - 3; i > 0; i -= 3 {
		entero = entero[:i] + "," + entero[i:]
	}

	return signo + entero + "." + decimales
}

// cantidad quita los ceros de sobra: 2, 1.5, 0.25.
func cantidad(n float64) string {
	return strings.TrimRight(strings.TrimRight(strconv.FormatFloat(n, 'f', 3, 64), "0"), ".")
}

func fechaHora(t time.Time) string { return t.Format("02/01/2006 15:04") }

func opcional(v *string) string {
	if v == nil {
		return ""
	}

	return *v
}

func capital(s string) string {
	if s == "" {
		return s
	}

	return strings.ToUpper(s[:1]) + s[1:]
}
