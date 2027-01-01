// Lo que habla con SUNAT. Copiado de bodegared (services/facturacion).
package facturacion

import (
	"archive/zip"
	"bytes"
	"context"
	"encoding/base64"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"regexp"
	"strconv"
	"strings"
	"time"
)

// Estados de un comprobante frente a SUNAT.
const (
	Pendiente = "pendiente"
	Aceptado  = "aceptado"
	Observado = "observado"
	Rechazado = "rechazado"
	ConError  = "error"
)

// Respuesta es lo que contestó SUNAT. Tener CDR no significa que aceptó: lo dice
// el código.
type Respuesta struct {
	Estado  string
	Codigo  *string
	Mensaje string
	Notas   []string
	CDR     []byte
}

// Acceso es con qué se entra a SUNAT.
type Acceso struct {
	Produccion bool
	RUC        string
	Usuario    string
	Clave      string
}

func direccion(variable, porDefecto string) string {
	if v := os.Getenv(variable); v != "" {
		return strings.TrimRight(v, "/")
	}

	return porDefecto
}

func (a Acceso) servicio() string {
	if a.Produccion {
		return direccion("SUNAT_URL_PRODUCCION", "https://e-factura.sunat.gob.pe/ol-ti-itcpfegem/billService")
	}

	return direccion("SUNAT_URL_BETA", "https://e-beta.sunat.gob.pe/ol-ti-itcpfegem-beta/billService")
}

var clienteHTTP = &http.Client{Timeout: 40 * time.Second}

func codigoDeRechazo(codigo string) bool {
	n, err := strconv.Atoi(codigo)

	return err == nil && n >= 2000 && n <= 3999
}

func fallo(codigo, mensaje string) Respuesta {
	r := Respuesta{Estado: ConError, Mensaje: mensaje}
	if codigo != "" {
		r.Codigo = &codigo
	}
	if codigoDeRechazo(codigo) {
		r.Estado = Rechazado
	}

	return r
}

func sinConexion(err error) Respuesta {
	slog.Error("No se pudo enviar a SUNAT", "error", err)

	return fallo("", "No se pudo conectar con SUNAT. Reintenta en unos minutos.")
}

func conCDR(cdr []byte) Respuesta {
	codigo, mensaje, notas, err := leerCDR(cdr)
	if err != nil {
		return Respuesta{Estado: ConError, Mensaje: "SUNAT respondió con un CDR que no se pudo leer.", CDR: cdr}
	}

	r := Respuesta{Estado: ConError, Codigo: &codigo, Mensaje: mensaje, Notas: notas, CDR: cdr}
	n, errCodigo := strconv.Atoi(codigo)
	switch {
	case codigoDeRechazo(codigo):
		r.Estado = Rechazado
	case errCodigo != nil:
	case n == 0 && len(notas) == 0:
		r.Estado = Aceptado
	case n == 0 || n >= 4000:
		r.Estado = Observado
	}

	return r
}

func leerCDR(cdr []byte) (codigo, mensaje string, notas []string, err error) {
	z, err := zip.NewReader(bytes.NewReader(cdr), int64(len(cdr)))
	if err != nil {
		return
	}
	for _, f := range z.File {
		if !strings.HasSuffix(strings.ToLower(f.Name), ".xml") {
			continue
		}
		var r io.ReadCloser
		if r, err = f.Open(); err != nil {
			return
		}
		var doc struct {
			Notas       []string `xml:"Note"`
			Codigo      string   `xml:"DocumentResponse>Response>ResponseCode"`
			Descripcion string   `xml:"DocumentResponse>Response>Description"`
		}
		d := xml.NewDecoder(io.LimitReader(r, 5<<20))
		// Los CDR suelen declararse ISO-8859-1.
		d.CharsetReader = func(_ string, entrada io.Reader) (io.Reader, error) {
			crudo, err := io.ReadAll(entrada)
			if err != nil {
				return nil, err
			}
			runas := make([]rune, len(crudo))
			for i, b := range crudo {
				runas[i] = rune(b)
			}

			return strings.NewReader(string(runas)), nil
		}
		err = d.Decode(&doc)
		r.Close()
		if err != nil {
			return
		}

		return strings.TrimSpace(doc.Codigo), strings.TrimSpace(doc.Descripcion), doc.Notas, nil
	}
	err = errors.New("el ZIP no trae ningún XML")

	return
}

func comprimir(nombre, contenido string) ([]byte, error) {
	var b bytes.Buffer
	z := zip.NewWriter(&b)
	f, err := z.Create(nombre + ".xml")
	if err != nil {
		return nil, err
	}
	if _, err := io.WriteString(f, contenido); err != nil {
		return nil, err
	}
	if err := z.Close(); err != nil {
		return nil, err
	}

	return b.Bytes(), nil
}

type sobre struct {
	CDR   string `xml:"Body>sendBillResponse>applicationResponse"`
	Falla *struct {
		Codigo  string `xml:"faultcode"`
		Mensaje string `xml:"faultstring"`
		Detalle string `xml:"detail>message"`
	} `xml:"Body>Fault"`
}

func (a Acceso) llamar(ctx context.Context, operacion string, parametros ...[2]string) (sobre, error) {
	var s sobre
	escapar := func(v string) string {
		var b bytes.Buffer
		_ = xml.EscapeText(&b, []byte(v))

		return b.String()
	}

	var cuerpo strings.Builder
	cuerpo.WriteString(`<?xml version="1.0" encoding="UTF-8"?>` +
		`<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:ser="http://service.sunat.gob.pe" ` +
		`xmlns:wsse="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd">` +
		`<soapenv:Header><wsse:Security><wsse:UsernameToken>` +
		`<wsse:Username>` + escapar(a.RUC+a.Usuario) + `</wsse:Username>` +
		`<wsse:Password Type="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-username-token-profile-1.0#PasswordText">` + escapar(a.Clave) + `</wsse:Password>` +
		`</wsse:UsernameToken></wsse:Security></soapenv:Header><soapenv:Body><ser:` + operacion + `>`)
	for _, p := range parametros {
		cuerpo.WriteString("<" + p[0] + ">" + escapar(p[1]) + "</" + p[0] + ">")
	}
	cuerpo.WriteString(`</ser:` + operacion + `></soapenv:Body></soapenv:Envelope>`)

	peticion, err := http.NewRequestWithContext(ctx, http.MethodPost, a.servicio(), strings.NewReader(cuerpo.String()))
	if err != nil {
		return s, err
	}
	peticion.Header.Set("Content-Type", "text/xml; charset=utf-8")
	peticion.Header.Set("SOAPAction", `"urn:`+operacion+`"`)

	res, err := clienteHTTP.Do(peticion)
	if err != nil {
		return s, err
	}
	defer res.Body.Close()
	contenido, err := io.ReadAll(io.LimitReader(res.Body, 10<<20))
	if err != nil {
		return s, err
	}
	if res.StatusCode == http.StatusUnauthorized {
		return s, errors.New("SUNAT no aceptó el usuario o la clave SOL")
	}
	if err := xml.Unmarshal(contenido, &s); err != nil || (res.StatusCode >= 400 && s.Falla == nil) {
		return s, fmt.Errorf("SUNAT respondió %d", res.StatusCode)
	}

	return s, nil
}

var soloDigitos = regexp.MustCompile(`\D`)

func (s sobre) respuestaDeFalla() Respuesta {
	codigo := soloDigitos.ReplaceAllString(s.Falla.Codigo, "")
	if codigo == "" {
		codigo = soloDigitos.ReplaceAllString(s.Falla.Mensaje, "")
	}
	mensaje := strings.TrimSpace(s.Falla.Mensaje)
	if d := strings.TrimSpace(s.Falla.Detalle); d != "" {
		mensaje += " | " + d
	}

	return fallo(codigo, mensaje)
}

func decodificar(b64 string) ([]byte, error) {
	return base64.StdEncoding.DecodeString(strings.Map(func(r rune) rune {
		if r == '\n' || r == '\r' || r == ' ' {
			return -1
		}

		return r
	}, b64))
}

// Enviar manda una boleta, factura o nota ya firmada y devuelve lo que contestó SUNAT.
func (a Acceso) Enviar(ctx context.Context, nombre, xmlFirmado string) Respuesta {
	comprimido, err := comprimir(nombre, xmlFirmado)
	if err != nil {
		return sinConexion(err)
	}
	s, err := a.llamar(ctx, "sendBill", [2]string{"fileName", nombre + ".zip"}, [2]string{"contentFile", base64.StdEncoding.EncodeToString(comprimido)})
	if err != nil {
		return sinConexion(err)
	}
	if s.Falla != nil {
		return s.respuestaDeFalla()
	}
	cdr, err := decodificar(s.CDR)
	if err != nil || len(cdr) == 0 {
		return fallo("", "SUNAT no devolvió la constancia (CDR). Vuelve a enviarlo en unos minutos.")
	}

	return conCDR(cdr)
}
