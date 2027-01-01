// El XML UBL 2.1, igual que el que armaba Greenter.
package facturacion

import (
	"fmt"
	"strconv"
	"strings"
	"time"
)

// Emisor es la empresa como sale en los XML.
type Emisor struct {
	RUC             string `json:"ruc"`
	RazonSocial     string `json:"razon_social"`
	NombreComercial string `json:"nombre_comercial"`
	Direccion       string `json:"direccion"`
	Departamento    string `json:"departamento"`
	Provincia       string `json:"provincia"`
	Distrito        string `json:"distrito"`
	Ubigeo          string `json:"ubigeo"`
}

type Cuota struct {
	Fecha string  `json:"fecha"`
	Monto float64 `json:"monto"`
}

// Referencia es el comprobante que una nota corrige.
type Referencia struct {
	Tipo   string `json:"tipo"`
	Serie  string `json:"serie"`
	Numero int64  `json:"numero"`
}

func (r Referencia) Documento() string { return fmt.Sprintf("%s-%d", r.Serie, r.Numero) }

// Documento es lo que hace falta de una boleta, factura o nota para su XML.
type Documento struct {
	Referencia
	Totales
	FechaEmision      time.Time
	Moneda            string
	FormaPago         string
	Cuotas            []Cuota
	ClienteTipoDoc    string
	ClienteNumDoc     string
	ClienteNombre     string
	ClienteDireccion  string
	MotivoCodigo      string
	MotivoDescripcion string
	Afectado          *Referencia
	Detalles          []Linea
}

// Firmado es un documento listo para archivar o enviar.
type Firmado struct {
	XML     string
	Resumen string // DigestValue: va impreso y en el QR
}

// Firmar arma el XML del documento y lo firma con el certificado .pem.
func Firmar(d Documento, e Emisor, certificadoPEM string) (Firmado, error) {
	raiz := factura(d, e)
	if EsNota(d.Tipo) {
		raiz = nota(d, e)
	}
	xml, resumen, err := firmar(raiz, certificadoPEM)

	return Firmado{xml, resumen}, err
}

// QR es el contenido del código de la representación impresa, según SUNAT.
func QR(d Documento, ruc, resumen string) string {
	return strings.Join([]string{
		ruc, d.Tipo, d.Serie, strconv.FormatInt(d.Numero, 10), monto(d.IGV), monto(d.Total),
		d.FechaEmision.Format(time.DateOnly), d.ClienteTipoDoc, d.ClienteNumDoc, resumen,
	}, "|")
}

const leyendaGratuita = "TRANSFERENCIA GRATUITA DE UN BIEN Y/O SERVICIO PRESTADO GRATUITAMENTE"

func monto(x float64) string { return strconv.FormatFloat(x, 'f', 2, 64) }

// corto escribe el número con los decimales que tiene, hasta diez.
func corto(x float64) string {
	s := strconv.FormatFloat(x, 'f', -1, 64)
	if _, decimales, _ := strings.Cut(s, "."); len(decimales) > 10 {
		return strings.TrimRight(strings.TrimRight(strconv.FormatFloat(x, 'f', 10, 64), "0"), ".")
	}

	return s
}

func oRaya(s string) string {
	if s == "" {
		return "-"
	}

	return s
}

func extensiones() *nodo {
	return el("ext:UBLExtensions", el("ext:UBLExtension", el("ext:ExtensionContent")))
}

func firmante(e Emisor) *nodo {
	return el("cac:Signature",
		txt("cbc:ID", "SIGN"+e.RUC),
		el("cac:SignatoryParty",
			el("cac:PartyIdentification", txt("cbc:ID", e.RUC)),
			el("cac:PartyName", cdata("cbc:Name", e.RazonSocial)),
		),
		el("cac:DigitalSignatureAttachment", el("cac:ExternalReference", txt("cbc:URI", "#GreenterSign"))),
	)
}

func vendedor(e Emisor) *nodo {
	return el("cac:AccountingSupplierParty", el("cac:Party",
		el("cac:PartyIdentification", txt("cbc:ID", e.RUC, "schemeID", "6")),
		si(e.NombreComercial != "", el("cac:PartyName", cdata("cbc:Name", e.NombreComercial))),
		el("cac:PartyLegalEntity",
			cdata("cbc:RegistrationName", e.RazonSocial),
			el("cac:RegistrationAddress",
				txt("cbc:ID", e.Ubigeo),
				txt("cbc:AddressTypeCode", "0000"),
				txt("cbc:CityName", oRaya(e.Provincia)),
				txt("cbc:CountrySubentity", oRaya(e.Departamento)),
				txt("cbc:District", oRaya(e.Distrito)),
				el("cac:AddressLine", cdata("cbc:Line", oRaya(e.Direccion))),
				el("cac:Country", txt("cbc:IdentificationCode", "PE")),
			),
		),
	))
}

func comprador(d Documento) *nodo {
	var direccion *nodo
	if d.ClienteDireccion != "" {
		direccion = el("cac:RegistrationAddress",
			el("cac:AddressLine", cdata("cbc:Line", d.ClienteDireccion)),
			el("cac:Country", txt("cbc:IdentificationCode", "PE")),
		)
	}

	return el("cac:AccountingCustomerParty", el("cac:Party",
		el("cac:PartyIdentification", txt("cbc:ID", d.ClienteNumDoc, "schemeID", d.ClienteTipoDoc)),
		el("cac:PartyLegalEntity", cdata("cbc:RegistrationName", d.ClienteNombre), direccion),
	))
}

type tributo struct{ id, nombre, codigo string }

var (
	igv = tributo{"1000", "IGV", "VAT"}
	exo = tributo{"9997", "EXO", "VAT"}
	ina = tributo{"9998", "INA", "FRE"}
	gra = tributo{"9996", "GRA", "FRE"}
)

func (t tributo) esquema() *nodo {
	return el("cac:TaxScheme", txt("cbc:ID", t.id), txt("cbc:Name", t.nombre), txt("cbc:TaxTypeCode", t.codigo))
}

func dinero(nombre, moneda string, x float64) *nodo {
	return txt(nombre, monto(x), "currencyID", moneda)
}

func leyendas(d Documento) []*nodo {
	n := []*nodo{cdata("cbc:Note", EnLetras(d.Total, d.Moneda), "languageLocaleID", "1000")}
	if d.OpGratuitas > 0 {
		n = append(n, cdata("cbc:Note", leyendaGratuita, "languageLocaleID", "1002"))
	}

	return n
}

func impuestos(d Documento) *nodo {
	sub := func(base, impuesto float64, t tributo) *nodo {
		if base <= 0 {
			return nil
		}

		return el("cac:TaxSubtotal",
			dinero("cbc:TaxableAmount", d.Moneda, base),
			dinero("cbc:TaxAmount", d.Moneda, impuesto),
			el("cac:TaxCategory", t.esquema()),
		)
	}

	return el("cac:TaxTotal",
		dinero("cbc:TaxAmount", d.Moneda, d.IGV),
		sub(d.OpGravadas, d.IGV, igv),
		sub(d.OpInafectas, 0, ina),
		sub(d.OpExoneradas, 0, exo),
		sub(d.OpGratuitas, d.IgvGratuitas, gra),
	)
}

func lineas(d Documento, elemento, cantidad string) []*nodo {
	nodos := make([]*nodo, len(d.Detalles))
	for i, l := range d.Detalles {
		porcentaje := "0"
		if strings.HasPrefix(l.Afectacion, "1") {
			porcentaje = "18"
		}
		t, precio, tipoDePrecio := igv, l.PrecioUnitario, "01"
		switch {
		case Gratuitas[l.Afectacion]:
			t, tipoDePrecio = gra, "02"
			if l.ValorGratuito != nil {
				precio = *l.ValorGratuito
			}
		case strings.HasPrefix(l.Afectacion, "2"):
			t = exo
		case strings.HasPrefix(l.Afectacion, "3"):
			t = ina
		}
		codigo := ""
		if l.Codigo != nil {
			codigo = *l.Codigo
		}

		nodos[i] = el(elemento,
			txt("cbc:ID", strconv.Itoa(i+1)),
			txt(cantidad, corto(l.Cantidad), "unitCode", l.Unidad),
			dinero("cbc:LineExtensionAmount", d.Moneda, l.Base),
			el("cac:PricingReference", el("cac:AlternativeConditionPrice",
				txt("cbc:PriceAmount", corto(precio), "currencyID", d.Moneda),
				txt("cbc:PriceTypeCode", tipoDePrecio),
			)),
			el("cac:TaxTotal",
				dinero("cbc:TaxAmount", d.Moneda, l.IGV),
				el("cac:TaxSubtotal",
					dinero("cbc:TaxableAmount", d.Moneda, l.Base),
					dinero("cbc:TaxAmount", d.Moneda, l.IGV),
					el("cac:TaxCategory",
						txt("cbc:Percent", porcentaje),
						txt("cbc:TaxExemptionReasonCode", l.Afectacion),
						t.esquema(),
					),
				),
			),
			el("cac:Item",
				cdata("cbc:Description", l.Descripcion),
				si(codigo != "", el("cac:SellersItemIdentification", txt("cbc:ID", codigo))),
			),
			el("cac:Price", txt("cbc:PriceAmount", corto(l.ValorUnitario), "currencyID", d.Moneda)),
		)
	}

	return nodos
}

func ubl(raiz string) *nodo {
	return el(raiz).con(
		"xmlns", "urn:oasis:names:specification:ubl:schema:xsd:"+raiz+"-2",
		"xmlns:cac", nsCAC, "xmlns:cbc", nsCBC, "xmlns:ds", nsDS, "xmlns:ext", nsEXT,
	)
}

// Lo que abre todo documento.
func cabecera(d Documento) []*nodo {
	return []*nodo{
		extensiones(),
		txt("cbc:UBLVersionID", "2.1"),
		txt("cbc:CustomizationID", "2.0"),
		txt("cbc:ID", d.Documento()),
		txt("cbc:IssueDate", d.FechaEmision.Format(time.DateOnly)),
		txt("cbc:IssueTime", d.FechaEmision.Format(time.TimeOnly)),
	}
}

func factura(d Documento, e Emisor) *nodo {
	n := ubl("Invoice")
	n.hijos = append(cabecera(d), txt("cbc:InvoiceTypeCode", d.Tipo, "listID", "0101"))
	n.hijos = append(n.hijos, leyendas(d)...)
	n.hijos = append(n.hijos,
		txt("cbc:DocumentCurrencyCode", d.Moneda),
		firmante(e),
		vendedor(e),
		comprador(d),
	)

	pago := func(hijos ...*nodo) {
		n.hijos = append(n.hijos, el("cac:PaymentTerms", append([]*nodo{txt("cbc:ID", "FormaPago")}, hijos...)...))
	}
	if d.FormaPago == "credito" {
		pago(txt("cbc:PaymentMeansID", "Credito"), dinero("cbc:Amount", d.Moneda, d.Total))
		for i, c := range d.Cuotas {
			pago(
				txt("cbc:PaymentMeansID", fmt.Sprintf("Cuota%03d", i+1)),
				dinero("cbc:Amount", d.Moneda, c.Monto),
				txt("cbc:PaymentDueDate", c.Fecha),
			)
		}
	} else {
		pago(txt("cbc:PaymentMeansID", "Contado"))
	}

	n.hijos = append(n.hijos, impuestos(d), el("cac:LegalMonetaryTotal",
		dinero("cbc:LineExtensionAmount", d.Moneda, Redondear(d.OpGravadas+d.OpExoneradas+d.OpInafectas, 2)),
		dinero("cbc:TaxInclusiveAmount", d.Moneda, d.Total),
		dinero("cbc:PayableAmount", d.Moneda, d.Total),
	))
	n.hijos = append(n.hijos, lineas(d, "cac:InvoiceLine", "cbc:InvoicedQuantity")...)

	return n
}

func nota(d Documento, e Emisor) *nodo {
	raiz, total, linea, cantidad := "CreditNote", "cac:LegalMonetaryTotal", "cac:CreditNoteLine", "cbc:CreditedQuantity"
	if d.Tipo == NotaDebito {
		raiz, total, linea, cantidad = "DebitNote", "cac:RequestedMonetaryTotal", "cac:DebitNoteLine", "cbc:DebitedQuantity"
	}

	n := ubl(raiz)
	n.hijos = append(cabecera(d), leyendas(d)...)
	n.hijos = append(n.hijos,
		txt("cbc:DocumentCurrencyCode", d.Moneda),
		el("cac:DiscrepancyResponse",
			txt("cbc:ReferenceID", d.Afectado.Documento()),
			txt("cbc:ResponseCode", d.MotivoCodigo),
			cdata("cbc:Description", d.MotivoDescripcion),
		),
		el("cac:BillingReference", el("cac:InvoiceDocumentReference",
			txt("cbc:ID", d.Afectado.Documento()),
			txt("cbc:DocumentTypeCode", d.Afectado.Tipo),
		)),
		firmante(e),
		vendedor(e),
		comprador(d),
		impuestos(d),
		el(total, dinero("cbc:PayableAmount", d.Moneda, d.Total)),
	)
	n.hijos = append(n.hijos, lineas(d, linea, cantidad)...)

	return n
}
