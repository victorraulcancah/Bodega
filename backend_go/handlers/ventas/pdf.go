package ventas

import (
	"go.laravel.com/web"

	"app/handlers/comprobantes"
	"app/impresos"
	"app/inquilino"
	"app/models"
)

// Pdf es la nota de venta para imprimir.
func Pdf(r *web.Request) *web.Response {
	venta, err := inquilino.DeRuta[models.Venta](r, "venta", "lineas.producto")
	if err != nil {
		return web.Fail(err)
	}
	formato, err := comprobantes.Formato(r)
	if err != nil {
		return web.Fail(err)
	}
	negocio, err := comprobantes.NegocioDe(r, venta.EmpresaID)
	if err != nil {
		return web.Fail(err)
	}
	pdf, err := impresos.Nota{Negocio: negocio, Venta: venta}.PDF(formato)
	if err != nil {
		return web.Fail(err)
	}

	return comprobantes.Archivo(pdf, "application/pdf", venta.NumeroCompleto()+"-"+formato+".pdf")
}
