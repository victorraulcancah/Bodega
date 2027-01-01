package facturacion

import (
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha1"
	"crypto/x509"
	"encoding/base64"
	"encoding/pem"
	"errors"
	"slices"
	"strings"
)

// nodo es un elemento XML. Se escribe de dos maneras: como se archiva y envía, y en la forma
// canónica (C14N) sobre la que se calculan el resumen y la firma.
type nodo struct {
	nombre string
	attrs  [][2]string
	texto  string
	cdata  bool
	hijos  []*nodo
}

// el crea un elemento con hijos; los nil se omiten, así un bloque opcional se escribe con si().
func el(nombre string, hijos ...*nodo) *nodo {
	n := &nodo{nombre: nombre}
	for _, h := range hijos {
		if h != nil {
			n.hijos = append(n.hijos, h)
		}
	}

	return n
}

// txt crea un elemento de texto; attrs va en pares nombre, valor.
func txt(nombre, texto string, attrs ...string) *nodo {
	return (&nodo{nombre: nombre, texto: texto}).con(attrs...)
}

func cdata(nombre, texto string, attrs ...string) *nodo {
	return (&nodo{nombre: nombre, texto: texto, cdata: true}).con(attrs...)
}

func (n *nodo) con(attrs ...string) *nodo {
	for i := 0; i+1 < len(attrs); i += 2 {
		n.attrs = append(n.attrs, [2]string{attrs[i], attrs[i+1]})
	}

	return n
}

func si(condicion bool, n *nodo) *nodo {
	if condicion {
		return n
	}

	return nil
}

var (
	textoXML    = strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;", "\r", "&#13;")
	atributoXML = strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;", `"`, "&quot;", "\t", "&#9;", "\n", "&#10;", "\r", "&#13;")
	textoC14N   = strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;", "\r", "&#xD;")
	atribC14N   = strings.NewReplacer("&", "&amp;", "<", "&lt;", `"`, "&quot;", "\t", "&#x9;", "\n", "&#xA;", "\r", "&#xD;")
)

// limpio quita los caracteres que XML 1.0 no admite.
func limpio(s string) string {
	return strings.Map(func(r rune) rune {
		if r < 0x20 && r != '\t' && r != '\n' && r != '\r' || r == 0xFFFE || r == 0xFFFF {
			return -1
		}

		return r
	}, s)
}

func (n *nodo) escribir(b *strings.Builder, canonico bool) {
	b.WriteString("<" + n.nombre)
	attrs := n.attrs
	if canonico {
		// C14N: primero las declaraciones de namespace, ordenadas, y después los atributos, ordenados.
		attrs = slices.Clone(attrs)
		slices.SortFunc(attrs, func(a, b [2]string) int {
			na, nb := strings.HasPrefix(a[0], "xmlns"), strings.HasPrefix(b[0], "xmlns")
			if na != nb {
				if na {
					return -1
				}
				return 1
			}

			return strings.Compare(a[0], b[0])
		})
	}
	for _, a := range attrs {
		escape := atributoXML
		if canonico {
			escape = atribC14N
		}
		b.WriteString(" " + a[0] + `="` + escape.Replace(limpio(a[1])) + `"`)
	}
	if len(n.hijos) == 0 && n.texto == "" && !n.cdata && !canonico {
		b.WriteString("/>")
		return
	}
	b.WriteString(">")
	switch {
	case n.texto == "" && !n.cdata:
	case canonico:
		b.WriteString(textoC14N.Replace(limpio(n.texto)))
	case n.cdata:
		b.WriteString("<![CDATA[" + strings.ReplaceAll(limpio(n.texto), "]]>", "]]]]><![CDATA[>") + "]]>")
	default:
		b.WriteString(textoXML.Replace(limpio(n.texto)))
	}
	for _, h := range n.hijos {
		if h != nil {
			h.escribir(b, canonico)
		}
	}
	b.WriteString("</" + n.nombre + ">")
}

func (n *nodo) canonico() string {
	var b strings.Builder
	n.escribir(&b, true)

	return b.String()
}

const (
	nsCAC = "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
	nsCBC = "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"
	nsDS  = "http://www.w3.org/2000/09/xmldsig#"
	nsEXT = "urn:oasis:names:specification:ubl:schema:xsd:CommonExtensionComponents-2"
	nsSAC = "urn:sunat:names:specification:ubl:peru:schema:xsd:SunatAggregateComponents-1"
)

var errSinCertificado = errors.New("falta el certificado")

type llave struct {
	privada      *rsa.PrivateKey
	certificados [][]byte
}

func leerLlave(pemTexto string) (*llave, error) {
	l := &llave{}
	resto := []byte(pemTexto)
	for {
		var bloque *pem.Block
		bloque, resto = pem.Decode(resto)
		if bloque == nil {
			break
		}
		switch bloque.Type {
		case "CERTIFICATE":
			l.certificados = append(l.certificados, bloque.Bytes)
		case "RSA PRIVATE KEY":
			k, err := x509.ParsePKCS1PrivateKey(bloque.Bytes)
			if err != nil {
				return nil, err
			}
			l.privada = k
		case "PRIVATE KEY":
			k, err := x509.ParsePKCS8PrivateKey(bloque.Bytes)
			if err != nil {
				return nil, err
			}
			rsaKey, ok := k.(*rsa.PrivateKey)
			if !ok {
				return nil, errors.New("la clave del certificado no es RSA")
			}
			l.privada = rsaKey
		}
	}
	if l.privada == nil {
		return nil, errors.New("el certificado no trae su clave privada")
	}
	if len(l.certificados) == 0 {
		return nil, errSinCertificado
	}

	return l, nil
}

// firmar devuelve el documento con la firma XMLDSig (enveloped, C14N, RSA-SHA1) dentro de su
// ext:ExtensionContent. raiz trae ese elemento vacío como primer descendiente.
func firmar(raiz *nodo, certificadoPEM string) (xml, resumen string, err error) {
	l, err := leerLlave(certificadoPEM)
	if err != nil {
		return "", "", err
	}

	digest := sha1.Sum([]byte(raiz.canonico()))
	resumen = base64.StdEncoding.EncodeToString(digest[:])

	signedInfo := el("ds:SignedInfo",
		el("ds:CanonicalizationMethod").con("Algorithm", "http://www.w3.org/TR/2001/REC-xml-c14n-20010315"),
		el("ds:SignatureMethod").con("Algorithm", nsDS+"rsa-sha1"),
		el("ds:Reference",
			el("ds:Transforms", el("ds:Transform").con("Algorithm", nsDS+"enveloped-signature")),
			el("ds:DigestMethod").con("Algorithm", nsDS+"sha1"),
			txt("ds:DigestValue", resumen),
		).con("URI", ""),
	)

	// Canonicalizado por separado, SignedInfo hereda los namespaces declarados en la raíz.
	suelto := *signedInfo
	for _, a := range raiz.attrs {
		if strings.HasPrefix(a[0], "xmlns") {
			suelto.attrs = append(suelto.attrs, a)
		}
	}
	firmable := sha1.Sum([]byte(suelto.canonico()))
	firma, err := rsa.SignPKCS1v15(rand.Reader, l.privada, crypto.SHA1, firmable[:])
	if err != nil {
		return "", "", err
	}

	datos := el("ds:X509Data")
	for _, c := range l.certificados {
		datos.hijos = append(datos.hijos, txt("ds:X509Certificate", base64.StdEncoding.EncodeToString(c)))
	}
	contenido := raiz.hijos[0].hijos[0].hijos[0]
	contenido.hijos = []*nodo{el("ds:Signature",
		signedInfo,
		txt("ds:SignatureValue", base64.StdEncoding.EncodeToString(firma)),
		el("ds:KeyInfo", datos),
	).con("Id", "GreenterSign")}

	var b strings.Builder
	b.WriteString(`<?xml version="1.0" encoding="utf-8"?>` + "\n")
	raiz.escribir(&b, false)
	b.WriteString("\n")

	return b.String(), resumen, nil
}
