// Package facturacion arma, firma y envía los comprobantes electrónicos: la
// parte que no depende de la base de datos.
package facturacion

import (
	_ "embed"
	"encoding/json"
	"math"
	"strings"
	"sync"
)

// Códigos del catálogo 01 de SUNAT.
const (
	Factura     = "01"
	Boleta      = "03"
	NotaCredito = "07"
	NotaDebito  = "08"
)

// TipoPorClave traduce el nombre que usa la API al código de SUNAT.
var TipoPorClave = map[string]string{"factura": Factura, "boleta": Boleta, "nota_credito": NotaCredito, "nota_debito": NotaDebito}

// ClaveDeTipo es el camino de vuelta.
var ClaveDeTipo = map[string]string{Factura: "factura", Boleta: "boleta", NotaCredito: "nota_credito", NotaDebito: "nota_debito"}

// EsNota dice si corrige a otro comprobante.
func EsNota(tipo string) bool { return tipo == NotaCredito || tipo == NotaDebito }

const (
	TasaIGV = 0.18
	// BoletaExigeClienteDesde: desde este importe una boleta identifica al cliente.
	BoletaExigeClienteDesde = 700
)

// SeriesPredeterminadas se crean al configurar la facturación de una empresa.
var SeriesPredeterminadas = []struct{ Tipo, Serie string }{
	{Factura, "F001"}, {Boleta, "B001"},
	{NotaCredito, "FC01"}, {NotaCredito, "BC01"},
	{NotaDebito, "FD01"}, {NotaDebito, "BD01"},
}

// Gratuitas son las afectaciones del catálogo 07 que no se cobran.
var Gratuitas = map[string]bool{
	"11": true, "12": true, "13": true, "14": true, "15": true, "16": true, "21": true,
	"31": true, "32": true, "33": true, "34": true, "35": true, "36": true, "37": true,
}

// MotivosCredito es el catálogo 09.
var MotivosCredito = map[string]string{
	"01": "Anulación de la operación",
	"02": "Anulación por error en el RUC",
	"03": "Corrección por error en la descripción",
	"04": "Descuento global",
	"05": "Descuento por ítem",
	"06": "Devolución total",
	"07": "Devolución por ítem",
	"08": "Bonificación",
	"09": "Disminución en el valor",
	"10": "Otros conceptos",
}

// MotivosDebito es el catálogo 10.
var MotivosDebito = map[string]string{
	"01": "Intereses por mora",
	"02": "Aumento en el valor",
	"03": "Penalidades u otros conceptos",
}

// Ubigeo es un distrito del Perú con su código (INEI).
type Ubigeo struct {
	Codigo       string `json:"codigo"`
	Distrito     string `json:"distrito"`
	Provincia    string `json:"provincia"`
	Departamento string `json:"departamento"`
}

//go:embed ubigeos.json
var ubigeosJSON []byte

var ubigeos = sync.OnceValue(func() []Ubigeo {
	var lista []Ubigeo
	if err := json.Unmarshal(ubigeosJSON, &lista); err != nil {
		panic(err)
	}

	return lista
})

// Ubigeos son todos los distritos.
func Ubigeos() []Ubigeo { return ubigeos() }

// LugarDe busca un distrito por su código.
func LugarDe(codigo string) (Ubigeo, bool) {
	for _, u := range ubigeos() {
		if u.Codigo == codigo {
			return u, true
		}
	}

	return Ubigeo{}, false
}

// Item es una línea como se pide: el precio incluye IGV y es lo que se paga.
type Item struct {
	Codigo        *string `json:"codigo"`
	Descripcion   string  `json:"descripcion"`
	Unidad        string  `json:"unidad"`
	Cantidad      float64 `json:"cantidad"`
	Precio        float64 `json:"precio"`
	ValorGratuito float64 `json:"valor_gratuito"`
	TipoIgv       string  `json:"tipo_igv"`
	Afectacion    string  `json:"afectacion"`
}

// Linea es un ítem con sus importes ya calculados.
type Linea struct {
	Codigo         *string  `json:"codigo"`
	Descripcion    string   `json:"descripcion"`
	Unidad         string   `json:"unidad"`
	Cantidad       float64  `json:"cantidad"`
	Afectacion     string   `json:"afectacion"`
	PrecioUnitario float64  `json:"precio_unitario"`
	ValorUnitario  float64  `json:"valor_unitario"`
	ValorGratuito  *float64 `json:"valor_gratuito"`
	Base           float64  `json:"base"`
	IGV            float64  `json:"igv"`
	Total          float64  `json:"total"`
}

type Totales struct {
	OpGravadas   float64 `json:"op_gravadas"`
	OpExoneradas float64 `json:"op_exoneradas"`
	OpInafectas  float64 `json:"op_inafectas"`
	OpGratuitas  float64 `json:"op_gratuitas"`
	IgvGratuitas float64 `json:"igv_gratuitas"`
	IGV          float64 `json:"igv"`
	Total        float64 `json:"total"`
}

// Redondear como el round() de PHP: 1.005 sube a 1.01.
func Redondear(x float64, decimales int) float64 {
	p := math.Pow10(decimales)

	return math.Round(x*p+math.Copysign(1e-7, x)) / p
}

func centimos(monto float64) int64 { return int64(math.Round(Redondear(monto, 2) * 100)) }

// Calcular saca la base y el IGV de cada línea a partir del precio con IGV: el
// IGV es la diferencia, así el total no se mueve un céntimo por redondeos.
func Calcular(items []Item) ([]Linea, Totales) {
	var gravadas, exoneradas, inafectas, gratuitas, igvGratuitas, igvTotal, total int64
	lineas := make([]Linea, 0, len(items))

	for _, item := range items {
		afectacion := item.Afectacion
		if afectacion == "" {
			switch item.TipoIgv {
			case "exonerado":
				afectacion = "20"
			case "inafecto":
				afectacion = "30"
			default:
				afectacion = "10"
			}
		}
		gravado := strings.HasPrefix(afectacion, "1")
		unidad := item.Unidad
		if unidad == "" {
			unidad = "NIU"
		}
		l := Linea{
			Codigo: item.Codigo, Descripcion: item.Descripcion, Unidad: unidad,
			Cantidad: item.Cantidad, Afectacion: afectacion,
		}

		var base, igv, cobrado int64
		if Gratuitas[afectacion] {
			// No se cobra: se declara el valor referencial (sin IGV) y su IGV aparte.
			valor := item.ValorGratuito
			base = centimos(valor * item.Cantidad)
			if gravado {
				igv = int64(math.Round(float64(base) * TasaIGV))
			}
			l.ValorGratuito = &valor
			gratuitas += base
			igvGratuitas += igv
		} else {
			cobrado = centimos(item.Precio * item.Cantidad)
			base = cobrado
			if gravado {
				base = int64(math.Round(float64(cobrado) / (1 + TasaIGV)))
			}
			igv = cobrado - base
			l.PrecioUnitario, l.ValorUnitario = item.Precio, item.Precio
			if gravado {
				l.ValorUnitario = Redondear(float64(base)/100/item.Cantidad, 10)
			}
			switch {
			case gravado:
				gravadas += base
			case strings.HasPrefix(afectacion, "2"):
				exoneradas += base
			default:
				inafectas += base
			}
			igvTotal += igv
			total += cobrado
		}
		l.Base, l.IGV, l.Total = float64(base)/100, float64(igv)/100, float64(cobrado)/100
		lineas = append(lineas, l)
	}

	soles := func(c int64) float64 { return float64(c) / 100 }

	return lineas, Totales{
		soles(gravadas), soles(exoneradas), soles(inafectas), soles(gratuitas), soles(igvGratuitas), soles(igvTotal), soles(total),
	}
}
