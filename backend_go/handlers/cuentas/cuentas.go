// Package cuentas atiende las cuentas por cobrar y por pagar.
package cuentas

import (
	"net/http"

	"go.laravel.com/date"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/cuentas"
	"app/inquilino"
	"app/models"
	"app/respuesta"
)

type Filtro struct {
	Estado *string `json:"estado"`
}

func (f *Filtro) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Estado, rule.In("pendientes", "pagadas")))
}

func pendientes(r *web.Request, tipo string) *web.Response {
	resumen, err := cuentas.Pendientes(r, tipo)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(resumen)
}

// Lo pendiente o, con estado=pagadas, lo último que se terminó de pagar.
func listar(r *web.Request, tipo string) *web.Response {
	filtro, err := respuesta.Filtros[Filtro](r)
	if err != nil {
		return web.Fail(err)
	}
	if filtro.Estado == nil || *filtro.Estado != "pagadas" {
		return pendientes(r, tipo)
	}
	resumen, err := cuentas.Saldadas(r, tipo)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(resumen)
}

func PorCobrar(r *web.Request) *web.Response { return listar(r, models.AbonoCobro) }

func PorPagar(r *web.Request) *web.Response { return listar(r, models.AbonoPago) }

type AbonoForm struct {
	ContactoID        *int64   `json:"contacto_id"`
	Monto             *float64 `json:"monto"`
	MedioPagoID       *int64   `json:"medio_pago_id"`
	DeCaja            *bool    `json:"de_caja"`
	ReferenciaExterna *string  `json:"referencia_externa"`
}

func (f *AbonoForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.ContactoID, rule.Required).Label("contacto"),
		rule.Field(&f.Monto, rule.Required, respuesta.Positivo("monto"), rule.Max(9999999.0)),
		rule.Field(&f.MedioPagoID, rule.Required).Label("medio de pago"),
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
	)
}

func abonar(r *web.Request, tipo string) *web.Response {
	form, err := r.Validate[AbonoForm]()
	if err != nil {
		return web.Fail(err)
	}
	a := cuentas.Abonar{
		ContactoID: *form.ContactoID, Monto: *form.Monto, MedioPagoID: *form.MedioPagoID,
		DeCaja: form.DeCaja != nil && *form.DeCaja,
	}
	if form.ReferenciaExterna != nil {
		a.Referencia = *form.ReferenciaExterna
	}
	if err := cuentas.Registrar(r, models.CurrentUser(r), tipo, a); err != nil {
		return web.Fail(err)
	}

	return pendientes(r, tipo)
}

func Cobrar(r *web.Request) *web.Response { return abonar(r, models.AbonoCobro) }

func Pagar(r *web.Request) *web.Response { return abonar(r, models.AbonoPago) }

type CorreccionForm struct {
	Monto             *float64 `json:"monto"`
	MedioPagoID       *int64   `json:"medio_pago_id"`
	DeCaja            *bool    `json:"de_caja"`
	MoverCaja         *bool    `json:"mover_caja"`
	ReferenciaExterna *string  `json:"referencia_externa"`
}

func (f *CorreccionForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Monto, rule.Required, respuesta.Positivo("monto"), rule.Max(9999999.0)),
		rule.Field(&f.MedioPagoID, rule.Required).Label("medio de pago"),
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
	)
}

func EditarAbono(r *web.Request) *web.Response {
	abono, err := inquilino.DeRuta[models.Abono](r, "abono")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[CorreccionForm]()
	if err != nil {
		return web.Fail(err)
	}
	c := cuentas.Correccion{
		Monto: *form.Monto, MedioPagoID: *form.MedioPagoID, DeCaja: form.DeCaja, MoverCaja: form.MoverCaja,
	}
	if form.ReferenciaExterna != nil {
		c.Referencia = *form.ReferenciaExterna
	}
	if err := cuentas.Editar(r, models.CurrentUser(r), abono, c); err != nil {
		return web.Fail(err)
	}

	return pendientes(r, abono.Tipo)
}

func AnularAbono(r *web.Request) *web.Response {
	abono, err := inquilino.DeRuta[models.Abono](r, "abono")
	if err != nil {
		return web.Fail(err)
	}
	if err := cuentas.Anular(r, models.CurrentUser(r), abono); err != nil {
		return web.Fail(err)
	}

	return pendientes(r, abono.Tipo)
}

type DeudaForm struct {
	ProveedorID *int64   `json:"proveedor_id"`
	Concepto    string   `json:"concepto"`
	Monto       *float64 `json:"monto"`
	Vence       *string  `json:"vence"`
}

func (f *DeudaForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.ProveedorID, rule.Required).Label("proveedor"),
		rule.Field(&f.Concepto, rule.Required, rule.Max(150)),
		rule.Field(&f.Monto, rule.Required, respuesta.Positivo("monto"), rule.Max(9999999.0)),
		rule.Field(&f.Vence, rule.DateFormat("2006-01-02")),
	)
}

func CrearDeuda(r *web.Request) *web.Response {
	form, err := r.Validate[DeudaForm]()
	if err != nil {
		return web.Fail(err)
	}
	var vence *date.Date
	if form.Vence != nil {
		fecha, err := date.Parse(*form.Vence)
		if err != nil {
			return web.Fail(err)
		}
		vence = &fecha
	}
	if err := cuentas.NuevaDeuda(r, models.CurrentUser(r), *form.ProveedorID, form.Concepto, *form.Monto, vence); err != nil {
		return web.Fail(err)
	}

	return pendientes(r, models.AbonoPago).WithStatus(http.StatusCreated)
}

func AnularDeuda(r *web.Request) *web.Response {
	deuda, err := inquilino.DeRuta[models.Deuda](r, "deuda")
	if err != nil {
		return web.Fail(err)
	}
	if err := cuentas.AnularDeuda(r, deuda); err != nil {
		return web.Fail(err)
	}

	return pendientes(r, models.AbonoPago)
}
