// Package credito atiende el estado de cuenta, los anticipos y la línea de
// crédito de un cliente.
package credito

import (
	"fmt"

	"go.laravel.com/date"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/credito"
	"app/falla"
	"app/handlers/comprobantes"
	"app/impresos"
	"app/inquilino"
	"app/models"
	"app/respuesta"
)

func cliente(r *web.Request) (*models.Contacto, error) {
	contacto, err := inquilino.DeRuta[models.Contacto](r, "contacto")
	if err == nil && contacto.Tipo != models.Cliente {
		err = falla.NoEncontrado()
	}

	return contacto, err
}

func responder(r *web.Request, c *models.Contacto) *web.Response {
	estado, err := credito.De(r, c)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(estado)
}

func Estado(r *web.Request) *web.Response {
	c, err := cliente(r)
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, c)
}

// Pdf es el estado de cuenta para imprimir o enviar.
func Pdf(r *web.Request) *web.Response {
	c, err := cliente(r)
	if err != nil {
		return web.Fail(err)
	}
	estado, err := credito.De(r, c)
	if err != nil {
		return web.Fail(err)
	}
	negocio, err := comprobantes.NegocioDe(r, c.EmpresaID)
	if err != nil {
		return web.Fail(err)
	}
	pdf, err := impresos.EstadoDeCuenta{Negocio: negocio, Estado: estado, Hoy: date.Now(r)}.PDF()
	if err != nil {
		return web.Fail(err)
	}

	return comprobantes.Archivo(pdf, "application/pdf", fmt.Sprintf("estado-de-cuenta-%d.pdf", c.ID))
}

type LineaForm struct {
	// Hay que enviarlo; nulo quita el tope.
	LimiteCredito validation.Sometimes[*float64] `json:"limite_credito"`
}

func (f *LineaForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.LimiteCredito, rule.Min(0.0), rule.Max(9999999.0)).Label("limite credito"),
	)
}

func Linea(r *web.Request) *web.Response {
	c, err := cliente(r)
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[LineaForm]()
	if err != nil {
		return web.Fail(err)
	}
	limite, enviado := form.LimiteCredito.Get()
	if !enviado {
		return web.Fail(falla.Campo("limite_credito", "El campo limite credito debe estar presente."))
	}
	if err := credito.FijarLinea(r, c, limite); err != nil {
		return web.Fail(err)
	}

	return responder(r, c)
}

type DineroForm struct {
	Monto             *float64 `json:"monto"`
	MedioPagoID       *int64   `json:"medio_pago_id"`
	DeCaja            *bool    `json:"de_caja"`
	ReferenciaExterna *string  `json:"referencia_externa"`
}

func (f *DineroForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Monto, rule.Required, respuesta.Positivo("monto"), rule.Max(9999999.0)),
		rule.Field(&f.MedioPagoID, rule.Required).Label("medio de pago"),
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
	)
}

func mover(r *web.Request, devolver bool) *web.Response {
	c, err := cliente(r)
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[DineroForm]()
	if err != nil {
		return web.Fail(err)
	}
	d := credito.Dinero{Monto: *form.Monto, MedioPagoID: *form.MedioPagoID, DeCaja: form.DeCaja == nil || *form.DeCaja}
	if form.ReferenciaExterna != nil {
		d.Referencia = *form.ReferenciaExterna
	}
	accion := credito.Anticipar
	if devolver {
		accion = credito.Devolver
	}
	if err := accion(r, models.CurrentUser(r), c, d); err != nil {
		return web.Fail(err)
	}

	return responder(r, c)
}

func Anticipar(r *web.Request) *web.Response { return mover(r, false) }

func Devolver(r *web.Request) *web.Response { return mover(r, true) }
