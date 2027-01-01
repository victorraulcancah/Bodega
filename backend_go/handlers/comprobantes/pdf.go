package comprobantes

import (
	"go.laravel.com/model"
	"go.laravel.com/web"

	"app/comprobantes"
	"app/facturacion"
	"app/falla"
	"app/impresos"
	"app/inquilino"
	"app/models"
)

// Formato es el de ?formato=: ticket si no se pide otro.
func Formato(r *web.Request) (string, error) {
	switch f := r.URL.Query().Get("formato"); f {
	case "":
		return impresos.Ticket, nil
	case impresos.Ticket, impresos.A4:
		return f, nil
	}

	return "", falla.Campo("formato", "El campo formato seleccionado no es válido.")
}

// NegocioDe es lo que encabeza los impresos de una bodega.
func NegocioDe(r *web.Request, empresa int64) (impresos.Negocio, error) {
	e, err := model.Query[models.Empresa]().Find(r, empresa)
	if err != nil {
		return impresos.Negocio{}, err
	}
	config, err := comprobantes.Configuracion(r, empresa)

	return impresos.Negocio{Empresa: &e, Config: config}, err
}

// Pdf es la representación impresa de un comprobante.
func Pdf(r *web.Request) *web.Response {
	ruta, err := delaRuta(r)
	if err != nil {
		return web.Fail(err)
	}
	formato, err := Formato(r)
	if err != nil {
		return web.Fail(err)
	}
	c, err := inquilino.Buscar[models.Comprobante](r, ruta.ID, "detalles", "afectado")
	if err != nil {
		return web.Fail(err)
	}
	negocio, err := NegocioDe(r, c.EmpresaID)
	if err != nil {
		return web.Fail(err)
	}
	if negocio.Config == nil {
		return web.Fail(falla.Campo("configuracion", "Primero configura tus datos de SUNAT."))
	}

	pdf, err := impresos.Comprobante{
		Negocio: negocio, Comprobante: c,
		Letras: facturacion.EnLetras(c.Total, c.Moneda),
		QR:     facturacion.QR(comprobantes.Documento(c, nil, nil), texto(negocio.Empresa.Ruc), texto(c.Hash)),
	}.PDF(formato)
	if err != nil {
		return web.Fail(err)
	}

	return Archivo(pdf, "application/pdf", texto(c.NombreArchivo)+"-"+formato+".pdf")
}
