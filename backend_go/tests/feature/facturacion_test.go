package feature_test

import (
	"archive/zip"
	"bytes"
	"encoding/base64"
	jsonv1 "encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"regexp"
	"strings"
	"testing"
	"time"

	"go.laravel.com/db"
	"go.laravel.com/laraveltest"
	"go.laravel.com/webtest"

	"app/models"
)

// sunat es una SUNAT de mentira: se firma de verdad y solo la entrega se simula.
type sunat struct {
	estado   string // aceptado, rechazado o error
	enviados []string
}

func sunatSimulado(t *testing.T) *sunat {
	t.Helper()
	s := &sunat{estado: "aceptado"}
	nombre := regexp.MustCompile(`<fileName>([^<]+)\.zip</fileName>`)
	servidor := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		cuerpo, _ := io.ReadAll(r.Body)
		if m := nombre.FindSubmatch(cuerpo); m != nil {
			s.enviados = append(s.enviados, string(m[1]))
		}
		switch s.estado {
		case "error":
			w.WriteHeader(http.StatusServiceUnavailable)
		case "rechazado":
			w.WriteHeader(http.StatusInternalServerError)
			io.WriteString(w, `<soap:Envelope xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"><soap:Body>`+
				`<soap:Fault><faultcode>soap:Client.2017</faultcode><faultstring>Rechazo simulado</faultstring></soap:Fault>`+
				`</soap:Body></soap:Envelope>`)
		default:
			var comprimido bytes.Buffer
			z := zip.NewWriter(&comprimido)
			f, _ := z.Create("R-cdr.xml")
			io.WriteString(f, `<ApplicationResponse><DocumentResponse><Response><ResponseCode>0</ResponseCode>`+
				`<Description>Aceptado</Description></Response></DocumentResponse></ApplicationResponse>`)
			z.Close()
			io.WriteString(w, `<soap:Envelope xmlns:soap="http://schemas.xmlsoap.org/soap/envelope/"><soap:Body>`+
				`<br:sendBillResponse xmlns:br="http://service.sunat.gob.pe"><applicationResponse>`+
				base64.StdEncoding.EncodeToString(comprimido.Bytes())+
				`</applicationResponse></br:sendBillResponse></soap:Body></soap:Envelope>`)
		}
	}))
	t.Cleanup(servidor.Close)
	// Nunca a la SUNAT de verdad, tampoco la de pruebas.
	t.Setenv("SUNAT_URL_BETA", servidor.URL)
	t.Setenv("SUNAT_URL_PRODUCCION", servidor.URL)

	return s
}

func facturando(t *testing.T) (*tienda, *sunat) {
	t.Helper()
	falsa := sunatSimulado(t)
	s := abrirTienda(t)
	s.ruc(s.empresa.ID, "20000000001")

	return s, falsa
}

func (s *tienda) ruc(empresa int64, ruc string) {
	s.t.Helper()
	if _, err := db.Table("empresas").WhereEq("id", empresa).Update(s.c.Context(), db.Values{"ruc": ruc}); err != nil {
		s.t.Fatal(err)
	}
}

func subirDatos(t *testing.T, cliente *laraveltest.Client, certificado []byte, cambios map[string]string) *webtest.Response {
	t.Helper()
	campos := url.Values{}
	for clave, valor := range map[string]string{
		"razon_social": "EMPRESA DE PRUEBA SAC", "direccion": "Av. Siempre Viva 123", "ubigeo": "150101",
		"usuario_sol": "MODDATOS", "clave_sol": "moddatos", "entorno": "beta",
	} {
		campos.Set(clave, valor)
	}
	for clave, valor := range cambios {
		if valor == "" {
			campos.Del(clave)
		} else {
			campos.Set(clave, valor)
		}
	}
	if certificado == nil {
		return cliente.Upload("/api/facturacion/configuracion", campos)
	}

	return cliente.Upload("/api/facturacion/configuracion", campos,
		webtest.File{Field: "certificado", Name: "certificado.pem", Content: certificado})
}

func certificadoDePrueba(t *testing.T) []byte {
	t.Helper()
	pem, err := os.ReadFile("../../facturacion/testdata/certificado-de-prueba.pem")
	if err != nil {
		t.Fatal(err)
	}

	return pem
}

func configurar(t *testing.T, cliente *laraveltest.Client) {
	t.Helper()
	subirDatos(t, cliente, certificadoDePrueba(t), nil).AssertOK()
}

func boleta(cambios json) json {
	b := json{"tipo": "boleta", "detalles": []json{{"descripcion": "Arroz 5 kg", "cantidad": 2, "precio": 50}}}
	for k, v := range cambios {
		b[k] = v
	}

	return b
}

func factura(cambios json) json {
	f := boleta(json{"tipo": "factura", "cliente": json{"num_doc": "20123456789", "nombre": "CLIENTE SAC"}})
	for k, v := range cambios {
		f[k] = v
	}

	return f
}

type emitido struct {
	ID             int64 `json:"id"`
	NumeroCompleto string
	Comprobante    *struct {
		ID int64 `json:"id"`
	} `json:"comprobante"`
}

func leerEmitido(r *webtest.Response) emitido { return r.JSON[data[emitido]]().Data }

func (s *tienda) contar(tabla string, esperado int) {
	s.t.Helper()
	n, err := db.Table(tabla).Count(s.c.Context())
	if err != nil {
		s.t.Fatal(err)
	}
	if n != esperado {
		s.t.Fatalf("%s: %d filas, se esperaban %d", tabla, n, esperado)
	}
}

func (s *tienda) ultimoDeSerie(serie string, esperado int64) {
	s.t.Helper()
	fila, err := db.Table("series").WhereEq("serie", serie).Value[int64](s.c.Context(), "ultimo_numero")
	if err != nil {
		s.t.Fatal(err)
	}
	if fila != esperado {
		s.t.Fatalf("serie %s va en %d, se esperaba %d", serie, fila, esperado)
	}
}

func TestElDuenoSubeSuCertificadoYLosSecretosQuedanCifrados(t *testing.T) {
	s, _ := facturando(t)
	r := subirDatos(t, s.dueno, certificadoDePrueba(t), nil).AssertOK().
		AssertJSONPath("data.certificado.titular", "EMPRESA DE PRUEBA SAC").
		AssertJSONPath("data.departamento", "Lima").
		AssertJSONCount("advertencias", 0)
	if cuerpo := r.Body; strings.Contains(cuerpo, "PRIVATE KEY") || strings.Contains(cuerpo, "clave_sol") {
		t.Fatal("la respuesta lleva secretos")
	}

	for _, columna := range []string{"certificado", "clave_sol", "usuario_sol"} {
		guardado, err := db.Table("configuraciones_sunat").Value[string](s.c.Context(), columna)
		if err != nil {
			t.Fatal(err)
		}
		if strings.Contains(guardado, "PRIVATE KEY") || strings.Contains(strings.ToLower(guardado), "moddatos") {
			t.Fatalf("%s quedó sin cifrar", columna)
		}
	}
	s.dueno.GetJSON("/api/facturacion/series").AssertOK().AssertJSONCount("data", 6)

	// Después se puede cambiar un dato sin volver a subir nada.
	subirDatos(t, s.dueno, nil, map[string]string{"razon_social": "NUEVO NOMBRE SAC", "usuario_sol": "", "clave_sol": ""}).
		AssertOK().AssertJSONPath("data.usuario_sol", "MODDATOS")
}

func TestRechazaUnArchivoQueNoEsCertificado(t *testing.T) {
	s, _ := facturando(t)
	subirDatos(t, s.dueno, []byte("hola"), nil).AssertStatus(422).AssertInvalid("certificado")
}

func TestLaPrimeraVezHayQueSubirTodo(t *testing.T) {
	s, _ := facturando(t)
	subirDatos(t, s.dueno, nil, map[string]string{"usuario_sol": "", "ubigeo": "999999"}).
		AssertStatus(422).AssertInvalid("certificado", "usuario_sol", "ubigeo")
}

func TestUnVendedorEmitePeroNoTocaLaConfiguracion(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	vendedor := s.c.WithToken(token(t, s.c, usuario(t, s.c, &s.empresa, models.Vendedor)))

	vendedor.GetJSON("/api/facturacion/configuracion").AssertForbidden()
	vendedor.PostJSON("/api/comprobantes", boleta(nil)).AssertCreated()
}

func TestSinConfigurarNoSePuedeEmitir(t *testing.T) {
	s, _ := facturando(t)
	s.dueno.PostJSON("/api/comprobantes", boleta(nil)).AssertStatus(422).AssertInvalid("configuracion")
}

func TestEmiteUnaBoletaNumeradaFirmadaYAceptada(t *testing.T) {
	s, falsa := facturando(t)
	configurar(t, s.dueno)

	id := leerEmitido(s.dueno.PostJSON("/api/comprobantes", boleta(nil)).AssertCreated().
		AssertJSONPath("data.numero_completo", "B001-1").
		AssertJSONPath("data.cliente.nombre", "CLIENTES VARIOS").
		AssertJSONPath("data.totales.total", 100).
		AssertJSONPath("data.totales.gravadas", 84.75).
		AssertJSONPath("data.totales.igv", 15.25).
		AssertJSONPath("data.sunat.estado", "aceptado")).ID

	xml := s.dueno.GetJSON(ruta("/api/comprobantes/%d/xml", id)).AssertOK().Body
	if !strings.Contains(xml, "<ds:SignatureValue>") || !strings.Contains(xml, "B001-1") {
		t.Fatal("el XML no va firmado o no lleva su número")
	}
	if strings.Join(falsa.enviados, ",") != "20000000001-03-B001-1" {
		t.Fatalf("enviados: %v", falsa.enviados)
	}
	s.dueno.PostJSON("/api/comprobantes", boleta(nil)).AssertJSONPath("data.numero_completo", "B001-2")
}

func TestReintentarConLaMismaReferenciaNoDuplica(t *testing.T) {
	s, falsa := facturando(t)
	configurar(t, s.dueno)
	datos := boleta(json{"referencia_externa": "venta-001"})

	primero := leerEmitido(s.dueno.PostJSON("/api/comprobantes", datos).AssertCreated()).ID
	s.dueno.PostJSON("/api/comprobantes", datos).AssertOK().AssertJSONPath("data.id", primero)
	s.contar("comprobantes", 1)
	if len(falsa.enviados) != 1 {
		t.Fatalf("enviados: %v", falsa.enviados)
	}
}

func TestReglasDelClienteDelComprobante(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)

	s.dueno.PostJSON("/api/comprobantes", boleta(json{"tipo": "factura"})).
		AssertStatus(422).AssertInvalid("cliente.num_doc")
	grande := []json{{"descripcion": "Compra grande", "cantidad": 1, "precio": 700}}
	s.dueno.PostJSON("/api/comprobantes", boleta(json{"detalles": grande})).
		AssertStatus(422).AssertInvalid("cliente.num_doc")
	s.dueno.PostJSON("/api/comprobantes", boleta(json{
		"detalles": grande, "cliente": json{"num_doc": "45678912", "nombre": "Ana"},
	})).AssertCreated()
	// Un rechazo por datos no gasta numeración.
	s.ultimoDeSerie("F001", 0)
}

func TestCalculaExoneradasYGratuitas(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)

	s.dueno.PostJSON("/api/comprobantes", factura(json{"detalles": []json{
		{"descripcion": "Gravado", "cantidad": 3, "precio": 3.5},
		{"descripcion": "Exonerado", "cantidad": 1, "precio": 10, "tipo_igv": "exonerado"},
		{"descripcion": "Regalo", "cantidad": 1, "afectacion": "15", "valor_gratuito": 5},
	}})).AssertCreated().
		AssertJSONPath("data.totales.total", 20.5).
		AssertJSONPath("data.totales.gravadas", 8.9).
		AssertJSONPath("data.totales.igv", 1.6).
		AssertJSONPath("data.totales.exoneradas", 10).
		AssertJSONPath("data.totales.gratuitas", 5)
}

func TestCadaLineaNecesitaSuPrecio(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)

	s.dueno.PostJSON("/api/comprobantes", boleta(json{"detalles": []json{
		{"descripcion": "Sin precio", "cantidad": 1},
		{"descripcion": "Regalo sin valor", "cantidad": 1, "afectacion": "15"},
	}})).AssertStatus(422).AssertInvalid("detalles.0.precio", "detalles.1.valor_gratuito")
}

func TestVentaAlCreditoExigeCuotasQueSumenElTotal(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	fecha := time.Now().AddDate(0, 0, 15).Format(time.DateOnly)
	credito := func(monto float64) json {
		return factura(json{"forma_pago": "credito", "cuotas": []json{{"fecha": fecha, "monto": monto}}})
	}

	s.dueno.PostJSON("/api/comprobantes", credito(90)).AssertStatus(422).AssertInvalid("cuotas")
	s.dueno.PostJSON("/api/comprobantes", credito(100)).AssertCreated().AssertJSONPath("data.forma_pago", "credito")
}

func nota(tipo string, comprobante int64, cambios json) json {
	n := json{"tipo": tipo, "comprobante_id": comprobante, "motivo_codigo": "01"}
	for k, v := range cambios {
		n[k] = v
	}

	return n
}

func TestNotaDeCreditoAnulaYNoSuperaElSaldo(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	id := leerEmitido(s.dueno.PostJSON("/api/comprobantes", boleta(nil))).ID

	s.dueno.PostJSON("/api/notas", nota("nota_credito", id, nil)).AssertCreated().
		AssertJSONPath("data.numero_completo", "BC01-1").
		AssertJSONPath("data.afectado.numero_completo", "B001-1").
		AssertJSONPath("data.totales.total", 100).
		AssertJSONPath("data.sunat.estado", "aceptado")
	s.dueno.PostJSON("/api/notas", nota("nota_credito", id, nil)).AssertStatus(422).AssertInvalid("detalles")
}

func TestNotaDeDebitoSobreFactura(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	id := leerEmitido(s.dueno.PostJSON("/api/comprobantes", factura(nil))).ID

	s.dueno.PostJSON("/api/notas", nota("nota_debito", id, nil)).AssertStatus(422).AssertInvalid("detalles")
	s.dueno.PostJSON("/api/notas", nota("nota_debito", id, json{
		"detalles": []json{{"descripcion": "Interés por mora", "cantidad": 1, "precio": 5}},
	})).AssertCreated().
		AssertJSONPath("data.numero_completo", "FD01-1").
		AssertJSONPath("data.totales.total", 5)
}

func TestNoHayNotasSobreComprobantesRechazados(t *testing.T) {
	s, falsa := facturando(t)
	configurar(t, s.dueno)
	falsa.estado = "rechazado"
	id := leerEmitido(s.dueno.PostJSON("/api/comprobantes", boleta(nil)).
		AssertJSONPath("data.sunat.estado", "rechazado")).ID

	s.dueno.PostJSON("/api/notas", nota("nota_credito", id, nil)).AssertStatus(422).AssertInvalid("comprobante_id")
}

func TestSiSunatFallaSePuedeReenviarYUnaVezAceptadoYaNo(t *testing.T) {
	s, falsa := facturando(t)
	configurar(t, s.dueno)
	falsa.estado = "error"
	id := leerEmitido(s.dueno.PostJSON("/api/comprobantes", boleta(nil)).AssertCreated().
		AssertJSONPath("data.sunat.estado", "error")).ID
	s.dueno.GetJSON(ruta("/api/comprobantes/%d/cdr", id)).AssertNotFound()

	falsa.estado = "aceptado"
	enviar := ruta("/api/comprobantes/%d/enviar", id)
	s.dueno.PostJSON(enviar, nil).AssertOK().AssertJSONPath("data.sunat.estado", "aceptado")
	s.dueno.PostJSON(enviar, nil).AssertStatus(422)
}

func unaPagina(t *testing.T, r *webtest.Response, formato string) {
	t.Helper()
	r.AssertOK().AssertHeader("Content-Type", "application/pdf")
	pdf := r.Body
	if !strings.HasPrefix(pdf, "%PDF") {
		t.Fatalf("%s: no es un PDF", formato)
	}
	if n := len(regexp.MustCompile(`/Type\s*/Page[^s]`).FindAllString(pdf, -1)); n != 1 {
		t.Fatalf("%s: %d páginas, se esperaba 1", formato, n)
	}
}

func TestDescargaTicketA4XmlYCdr(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	id := leerEmitido(s.dueno.PostJSON("/api/comprobantes", factura(nil))).ID

	for _, formato := range []string{"ticket", "a4"} {
		unaPagina(t, s.dueno.Get(ruta("/api/comprobantes/%d/pdf?formato="+formato, id)), formato)
	}
	s.dueno.GetJSON(ruta("/api/comprobantes/%d/pdf?formato=carta", id)).AssertStatus(422)
	s.dueno.Get(ruta("/api/comprobantes/%d/xml", id)).AssertOK().AssertSee("<ds:Signature")
	s.dueno.Get(ruta("/api/comprobantes/%d/cdr", id)).AssertOK().AssertHeader("Content-Type", "application/zip")
	s.dueno.GetJSON("/api/comprobantes?buscar=F001&tipo=factura").AssertOK().AssertJSONCount("data", 1)
	s.dueno.GetJSON("/api/comprobantes?buscar=F001-1").AssertOK().AssertJSONCount("data", 1)
}

func TestOtraEmpresaNoVeNiUsaComprobantesAjenos(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	ajeno := leerEmitido(s.dueno.PostJSON("/api/comprobantes", boleta(nil))).ID

	empresa := bodega(t, s.c, -10, 30)
	s.ruc(empresa.ID, "20999999999")
	otro := s.c.WithToken(token(t, s.c, usuario(t, s.c, &empresa, models.Dueno)))
	configurar(t, otro)

	otro.GetJSON("/api/comprobantes").AssertOK().AssertJSONCount("data", 0)
	otro.GetJSON(ruta("/api/comprobantes/%d", ajeno)).AssertNotFound()
	otro.GetJSON(ruta("/api/comprobantes/%d/pdf", ajeno)).AssertNotFound()
	otro.PostJSON("/api/notas", nota("nota_credito", ajeno, nil)).AssertStatus(422).AssertInvalid("comprobante_id")
	// Su numeración es independiente.
	otro.PostJSON("/api/comprobantes", boleta(nil)).AssertJSONPath("data.numero_completo", "B001-1")
}

func TestLaSerieContinuaDondeSeIndiqueYNoRetrocede(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	serie := func(numero int) json { return json{"tipo": "boleta", "serie": "b001", "ultimo_numero": numero} }

	s.dueno.PostJSON("/api/facturacion/series", serie(150)).AssertOK().AssertJSONPath("data.serie", "B001")
	s.dueno.PostJSON("/api/comprobantes", boleta(nil)).AssertJSONPath("data.numero_completo", "B001-151")
	s.dueno.PostJSON("/api/facturacion/series", serie(10)).AssertStatus(422).AssertInvalid("ultimo_numero")
}

func conBoleta() json { return json{"comprobante": json{"tipo": "boleta"}} }

func TestCobrarConBoletaEmiteYQuedaUnidaALaVenta(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	lineas := []json{linea(s.galleta, "Caja x 48", 1), suelto(s.arroz, "medida", 0.25), suelto(s.arroz, "monto", 2)}
	extra := json{"referencia_externa": "app-1", "comprobante": json{"tipo": "boleta"}}

	id := leerEmitido(s.vender("Efectivo", extra, lineas...).AssertCreated().
		AssertJSONPath("data.total", 37.2).
		AssertJSONPath("data.comprobante.numero_completo", "B001-1").
		AssertJSONPath("data.comprobante.estado", "aceptado")).Comprobante.ID

	// Con boleta la venta ya no se cambia.
	venta, err := db.Table("ventas").Value[int64](s.c.Context(), "id")
	if err != nil {
		t.Fatal(err)
	}
	s.dueno.PutJSON(ruta("/api/ventas/%d", venta), json{
		"lineas": []json{linea(s.galleta, "Caja x 48", 1)}, "medio_pago_id": s.medio("Efectivo"), "recibido": 100,
	}).AssertInvalid("venta")

	// El comprobante declara exactamente lo que se cobró.
	s.dueno.GetJSON(ruta("/api/comprobantes/%d", id)).
		AssertJSONPath("data.totales.total", 37.2).
		AssertJSONPath("data.cliente.nombre", "CLIENTES VARIOS").
		AssertJSONPath("data.detalles.0.descripcion", "Galleta Soda - Caja x 48").
		AssertJSONPath("data.detalles.0.total", 34).
		AssertJSONPath("data.detalles.1.descripcion", "Arroz a granel").
		AssertJSONPath("data.detalles.1.unidad", "KGM").
		AssertJSONPath("data.detalles.1.cantidad", 0.25).
		AssertJSONPath("data.detalles.1.total", 1.2).
		AssertJSONPath("data.detalles.2.total", 2)

	// El reintento devuelve lo mismo: ni otra venta ni otra boleta.
	s.vender("Efectivo", extra, lineas...).AssertOK().AssertJSONPath("data.comprobante.id", id)
	s.contar("ventas", 1)
	s.contar("comprobantes", 1)
	s.dueno.GetJSON("/api/ventas").AssertJSONPath("data.0.comprobante.numero_completo", "B001-1")
}

func TestLaBoletaDeclaraLoRebajadoYLoRegalado(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	venta := s.vender("Efectivo", conBoleta(),
		con(linea(s.galleta, "Caja x 48", 1), "descuento", json{"tipo": "monto", "valor": 4}),
		con(linea(s.galleta, "Caja x 48", 1), "regalo", true),
	).AssertCreated().
		AssertJSONPath("data.total", 30).
		AssertJSONPath("data.comprobante.estado", "aceptado")
	id := leerEmitido(venta).Comprobante.ID

	// Se declara lo cobrado y, aparte, lo regalado como operación gratuita.
	r := s.dueno.GetJSON(ruta("/api/comprobantes/%d", id)).
		AssertJSONPath("data.totales.total", 30).
		AssertJSONPath("data.detalles.0.total", 30).
		AssertJSONPath("data.detalles.1.descripcion", "Galleta Soda - Caja x 48 (bonificación)").
		AssertJSONPath("data.detalles.1.afectacion", "15").
		AssertJSONPath("data.detalles.1.total", 0)
	var gratuitas struct {
		Data struct {
			Totales struct{ Gratuitas float64 }
		}
	}
	if err := jsonv1.Unmarshal([]byte(r.Body), &gratuitas); err != nil || gratuitas.Data.Totales.Gratuitas <= 0 {
		t.Fatalf("gratuitas: %v %v", gratuitas.Data.Totales.Gratuitas, err)
	}
	unaPagina(t, s.dueno.Get(ruta("/api/comprobantes/%d/pdf", id)), "ticket")
}

func TestSiNoSePuedeEmitirTampocoSeCobra(t *testing.T) {
	s, _ := facturando(t)
	caja := linea(s.galleta, "Caja x 48", 1)

	s.dueno.GetJSON("/api/facturacion/catalogos").
		AssertJSONPath("data.disponible", false).
		AssertJSONPath("data.motivo", "Primero configura tus datos de SUNAT.")
	s.vender("Efectivo", conBoleta(), caja).AssertStatus(422).AssertInvalid("configuracion")

	configurar(t, s.dueno)
	s.dueno.GetJSON("/api/facturacion/catalogos").
		AssertJSONPath("data.disponible", true).
		AssertJSONPath("data.entorno", "beta")
	s.vender("Efectivo", json{"comprobante": json{"tipo": "factura"}}, caja).
		AssertStatus(422).AssertInvalid("cliente.num_doc")

	// No quedó venta, ni salió stock, ni se gastó numeración.
	s.contar("ventas", 0)
	s.contar("comprobantes", 0)
	s.ultimoDeSerie("F001", 0)
	s.stock(s.galleta, 240)
}

func TestUnaNotaDeVentaSeConvierteDespues(t *testing.T) {
	s, falsa := facturando(t)
	configurar(t, s.dueno)
	venta := leerEmitido(s.vender("Efectivo", nil, linea(s.galleta, "Caja x 48", 1)).AssertCreated().
		AssertJSONPath("data.comprobante", nil)).ID
	emitir := ruta("/api/ventas/%d/comprobante", venta)
	pedido := json{"comprobante": json{"tipo": "boleta", "cliente": json{"num_doc": "45678912", "nombre": "Ana"}}}

	// SUNAT la rechaza: se puede emitir otra.
	falsa.estado = "rechazado"
	s.dueno.PostJSON(emitir, pedido).AssertOK().AssertJSONPath("data.comprobante.estado", "rechazado")
	falsa.estado = "aceptado"
	s.dueno.PostJSON(emitir, pedido).AssertOK().AssertJSONPath("data.comprobante.numero_completo", "B001-2")
	// Pedirla otra vez no duplica, y no puede tener además una factura.
	s.dueno.PostJSON(emitir, pedido).AssertOK().AssertJSONPath("data.comprobante.numero_completo", "B001-2")
	s.dueno.PostJSON(emitir, json{"comprobante": json{"tipo": "factura"}}).
		AssertStatus(422).AssertInvalid("comprobante")
	s.contar("comprobantes", 2)
	s.dueno.PostJSON(emitir, json{}).AssertStatus(422).AssertInvalid("comprobante")
	// Otra bodega no la alcanza.
	s.otraTienda().PostJSON(emitir, pedido).AssertNotFound()
}

func TestLaFacturaDeLoFiadoPideCuandoPagan(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	caja := linea(s.galleta, "Caja x 48", 1)
	pedido := json{"tipo": "factura", "cliente": json{"num_doc": "20123456789", "nombre": "CLIENTE SAC"}}
	fiar := func(comprobante json) *webtest.Response {
		return s.vender("Fiado", json{"comprobante": comprobante}, caja)
	}

	fiar(pedido).AssertStatus(422).AssertInvalid("comprobante.vence")
	pedido["vence"] = time.Now().AddDate(0, 0, 7).Format(time.DateOnly)
	id := leerEmitido(fiar(pedido).AssertCreated().AssertJSONPath("data.cliente", "CLIENTE SAC")).Comprobante.ID

	s.dueno.GetJSON(ruta("/api/comprobantes/%d", id)).
		AssertJSONPath("data.forma_pago", "credito").
		AssertJSONPath("data.cuotas.0.monto", 34)
}

func TestSinPermisoDeEmitirSoloHayNotaDeVenta(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	mostrador := s.empleado("Mostrador", "ventas.crear")
	pago := json{"medio_pago_id": s.medio("Efectivo"), "recibido": 100, "lineas": []json{linea(s.galleta, "Caja x 48", 1)}}

	conPedido := json{"comprobante": json{"tipo": "boleta"}}
	for k, v := range pago {
		conPedido[k] = v
	}
	mostrador.PostJSON("/api/ventas", conPedido).AssertStatus(422).AssertInvalid("comprobante")
	venta := leerEmitido(mostrador.PostJSON("/api/ventas", pago).AssertCreated()).ID
	mostrador.PostJSON(ruta("/api/ventas/%d/comprobante", venta), conBoleta()).AssertForbidden()
}

func TestAnularUnaVentaConBoletaEmiteSuNotaDeCredito(t *testing.T) {
	s, falsa := facturando(t)
	configurar(t, s.dueno)
	venta := leerEmitido(s.vender("Efectivo", conBoleta(), linea(s.galleta, "Caja x 48", 1)).AssertCreated()).ID
	anular := ruta("/api/ventas/%d/anular", venta)
	motivo := json{"motivo": "Devolución"}

	// SUNAT rechaza la nota: la venta queda anulada y se puede reintentar.
	falsa.estado = "rechazado"
	s.dueno.PostJSON(anular, motivo).AssertOK().
		AssertJSONPath("data.anulada.motivo", "Devolución").
		AssertJSONPath("data.comprobante.numero_completo", "B001-1").
		AssertJSONPath("data.comprobante.nota_credito.numero_completo", "BC01-1").
		AssertJSONPath("data.comprobante.nota_credito.estado", "rechazado")
	falsa.estado = "aceptado"
	s.dueno.PostJSON(anular, motivo).AssertOK().
		AssertJSONPath("data.comprobante.nota_credito.numero_completo", "BC01-2").
		AssertJSONPath("data.comprobante.nota_credito.estado", "aceptado")
	s.dueno.PostJSON(anular, motivo).AssertOK()
	s.contar("comprobantes", 3)
	// El stock volvió una sola vez.
	s.stock(s.galleta, 240)
}

func TestNoSeAnulaMientrasSunatNoRecibaElComprobante(t *testing.T) {
	s, falsa := facturando(t)
	configurar(t, s.dueno)
	falsa.estado = "error"
	venta := leerEmitido(s.vender("Efectivo", conBoleta(), linea(s.galleta, "Caja x 48", 1)).AssertCreated()).ID

	s.dueno.PostJSON(ruta("/api/ventas/%d/anular", venta), json{"motivo": "x"}).
		AssertStatus(422).AssertInvalid("comprobante")
	s.stock(s.galleta, 192)
	s.dueno.GetJSON(ruta("/api/ventas/%d", venta)).AssertJSONPath("data.anulada", nil)
}

func TestCadaProductoSeDeclaraConSuTipoDeIgv(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	if _, err := db.Table("productos").WhereEq("id", s.arroz.ID).
		Update(s.c.Context(), db.Values{"tipo_igv": "exonerado"}); err != nil {
		t.Fatal(err)
	}
	venta := s.vender("Efectivo", conBoleta(), linea(s.galleta, "Caja x 48", 1), suelto(s.arroz, "medida", 1)).
		AssertCreated()
	id := leerEmitido(venta).Comprobante.ID

	// La caja (S/ 34) lleva IGV; el kilo de arroz (S/ 4.20) no.
	s.dueno.GetJSON(ruta("/api/comprobantes/%d", id)).
		AssertJSONPath("data.totales.total", 38.2).
		AssertJSONPath("data.totales.gravadas", 28.81).
		AssertJSONPath("data.totales.igv", 5.19).
		AssertJSONPath("data.totales.exoneradas", 4.2).
		AssertJSONPath("data.detalles.1.afectacion", "20").
		AssertJSONPath("data.venta_id", leerEmitido(venta).ID)
}

func TestLaNotaDeVentaYElEstadoDeCuentaSalenEnPDF(t *testing.T) {
	s, _ := facturando(t)
	venta := leerEmitido(s.vender("Fiado", json{"cliente": "Rosa"},
		con(linea(s.galleta, "Caja x 48", 1), "descuento", json{"tipo": "monto", "valor": 4}),
		suelto(s.arroz, "medida", 1),
	).AssertCreated()).ID

	for _, formato := range []string{"ticket", "a4"} {
		unaPagina(t, s.dueno.Get(ruta("/api/ventas/%d/pdf?formato="+formato, venta)), formato)
	}
	cliente, err := db.Table("ventas").WhereEq("id", venta).Value[int64](s.c.Context(), "cliente_id")
	if err != nil {
		t.Fatal(err)
	}
	unaPagina(t, s.dueno.Get(ruta("/api/clientes/%d/estado-de-cuenta/pdf", cliente)), "estado de cuenta")

	s.empleado("Solo compras", "compras.ver").GetJSON(ruta("/api/ventas/%d/pdf", venta)).AssertForbidden()
	s.otraTienda().GetJSON(ruta("/api/ventas/%d/pdf", venta)).AssertNotFound()
}
