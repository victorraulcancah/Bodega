package facturacion

import (
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/hex"
	"errors"
	"fmt"
	"regexp"
	"slices"
	"time"
)

// TamanoMaximoKB: un .pem con cadena completa ronda los 15 KB.
const TamanoMaximoKB = 512

// Certificado es lo que se sabe de un .pem que sirve para firmar.
type Certificado struct {
	RUCs    []string
	Titular *string
	Vence   time.Time
	Huella  string
}

var rucEnSujeto = regexp.MustCompile(`\d+`)

var ruc = regexp.MustCompile(`^(10|15|16|17|20)\d{9}$`)

// Inspeccionar revisa que el .pem traiga una clave privada legible y su
// certificado, de quién es y hasta cuándo vale.
func Inspeccionar(pem string) (Certificado, error) {
	var c Certificado
	if pem == "" {
		return c, errors.New("No se recibió el certificado.")
	}
	if len(pem) > TamanoMaximoKB*1024 {
		return c, errors.New("El certificado no debe superar los 512 KB.")
	}
	l, err := leerLlave(pem)
	if errors.Is(err, errSinCertificado) {
		return c, errors.New("El archivo solo trae la clave privada: falta el certificado.")
	}
	if err != nil {
		return c, errors.New("El archivo no contiene una clave privada legible. Debe ser un .pem sin contraseña " +
			"(si tiene un .pfx/.p12, conviértalo con: openssl pkcs12 -in cert.pfx -out cert.pem -nodes).")
	}

	for _, der := range l.certificados {
		cert, err := x509.ParseCertificate(der)
		if err != nil {
			continue
		}
		publica, ok := cert.PublicKey.(*rsa.PublicKey)
		if !ok || !publica.Equal(&l.privada.PublicKey) {
			continue // certificados intermedios o raíz de la cadena
		}
		c.Vence = cert.NotAfter.In(time.Local)
		huella := sha256.Sum256(der)
		c.Huella = hex.EncodeToString(huella[:])
		if len(cert.Subject.Organization) > 0 {
			c.Titular = &cert.Subject.Organization[0]
		} else if cert.Subject.CommonName != "" {
			c.Titular = &cert.Subject.CommonName
		}
		// Cada entidad certificadora pone el RUC en un campo distinto del sujeto.
		for _, nombre := range cert.Subject.Names {
			for _, n := range rucEnSujeto.FindAllString(fmt.Sprint(nombre.Value), -1) {
				if ruc.MatchString(n) && !slices.Contains(c.RUCs, n) {
					c.RUCs = append(c.RUCs, n)
				}
			}
		}

		return c, nil
	}

	return c, errors.New("La clave privada no corresponde a ninguno de los certificados del archivo.")
}
