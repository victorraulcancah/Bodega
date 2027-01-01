package facturacion

import (
	"encoding/json"
	"os"
	"reflect"
	"regexp"
	"testing"
	"time"
)

// Los casos y lo esperado salieron de Greenter, la librería que armaba los XML
// antes. Si el resumen de la firma coincide, el XML es el mismo.
func TestElXMLEsElMismoQueArmabaGreenter(t *testing.T) {
	leer := func(nombre string, en any) {
		datos, err := os.ReadFile("testdata/" + nombre)
		if err != nil {
			t.Fatal(err)
		}
		if err := json.Unmarshal(datos, en); err != nil {
			t.Fatal(err)
		}
	}
	var casos struct {
		Emisor Emisor
		Casos  []struct {
			Nombre, Tipo, Serie, Moneda string
			Numero                      int64
			FormaPago                   string `json:"forma_pago"`
			Cuotas                      []Cuota
			Cliente                     struct {
				TipoDoc   string `json:"tipo_doc"`
				NumDoc    string `json:"num_doc"`
				Nombre    string
				Direccion string
			}
			MotivoCodigo      string `json:"motivo_codigo"`
			MotivoDescripcion string `json:"motivo_descripcion"`
			Afectado          *Referencia
			Items             []Item
		}
	}
	leer("casos.json", &casos)
	var esperado map[string]json.RawMessage
	leer("esperado.json", &esperado)
	pem, err := os.ReadFile("testdata/certificado-de-prueba.pem")
	if err != nil {
		t.Fatal(err)
	}

	for _, c := range casos.Casos {
		var quiere struct {
			Totales    Totales
			Lineas     []Linea
			QR, Letras string
			Digest     string
		}
		if err := json.Unmarshal(esperado[c.Nombre], &quiere); err != nil {
			t.Fatal(err)
		}
		lineas, totales := Calcular(c.Items)
		if totales != quiere.Totales {
			t.Errorf("%s: totales %+v, se esperaba %+v", c.Nombre, totales, quiere.Totales)
		}
		if !reflect.DeepEqual(lineas, quiere.Lineas) {
			a, _ := json.Marshal(lineas)
			b, _ := json.Marshal(quiere.Lineas)
			t.Errorf("%s: líneas\n%s\nse esperaba\n%s", c.Nombre, a, b)
		}

		d := Documento{
			Referencia: Referencia{c.Tipo, c.Serie, c.Numero}, Totales: totales,
			FechaEmision: time.Date(2026, 12, 31, 10, 20, 30, 0, time.UTC), Moneda: c.Moneda, FormaPago: c.FormaPago,
			Cuotas: c.Cuotas, ClienteTipoDoc: c.Cliente.TipoDoc, ClienteNumDoc: c.Cliente.NumDoc,
			ClienteNombre: c.Cliente.Nombre, ClienteDireccion: c.Cliente.Direccion,
			MotivoCodigo: c.MotivoCodigo, MotivoDescripcion: c.MotivoDescripcion, Afectado: c.Afectado, Detalles: lineas,
		}
		firmado, err := Firmar(d, casos.Emisor, string(pem))
		if err != nil {
			t.Fatal(err)
		}
		if firmado.Resumen != quiere.Digest {
			greenter, _ := os.ReadFile("testdata/" + c.Nombre + ".xml")
			sinFirma := regexp.MustCompile(`(?s)<ext:UBLExtensions>.*</ext:UBLExtensions>`)
			t.Errorf("%s: el XML no es igual\n%s\n%s", c.Nombre,
				sinFirma.ReplaceAllString(firmado.XML, ""), sinFirma.ReplaceAll(greenter, nil))
		}
		if qr := QR(d, casos.Emisor.RUC, firmado.Resumen); qr != quiere.QR {
			t.Errorf("%s: QR %q, se esperaba %q", c.Nombre, qr, quiere.QR)
		}
		if letras := EnLetras(totales.Total, c.Moneda); letras != quiere.Letras {
			t.Errorf("%s: %q, se esperaba %q", c.Nombre, letras, quiere.Letras)
		}
	}

	var letras map[string]string
	if err := json.Unmarshal(esperado["_letras"], &letras); err != nil {
		t.Fatal(err)
	}
	for numero, quiere := range letras {
		var n float64
		if err := json.Unmarshal([]byte(numero), &n); err != nil {
			t.Fatal(err)
		}
		if da := EnLetras(n, "PEN"); da != quiere {
			t.Errorf("%s: %q, se esperaba %q", numero, da, quiere)
		}
	}
}
