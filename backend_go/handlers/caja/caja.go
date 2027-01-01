// Package caja responde los turnos de caja.
package caja

import (
	"net/http"
	"strings"
	"time"

	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/caja"
	"app/inquilino"
	"app/models"
	"app/respuesta"
)

type movimiento struct {
	ID         int64   `json:"id"`
	Tipo       string  `json:"tipo"`
	Monto      float64 `json:"monto"`
	Motivo     string  `json:"motivo"`
	Fecha      string  `json:"fecha"`
	Usuario    *string `json:"usuario"`
	Automatico bool    `json:"automatico"`
	Anulado    bool    `json:"anulado"`
}

type turno struct {
	ID            int64          `json:"id"`
	Abierta       bool           `json:"abierta"`
	AbiertaEl     string         `json:"abierta_el"`
	AbiertaPor    *string        `json:"abierta_por"`
	CerradaEl     *string        `json:"cerrada_el"`
	CerradaPor    *string        `json:"cerrada_por"`
	MontoApertura float64        `json:"monto_apertura"`
	Cobros        []models.Cobro `json:"cobros"`
	Ingresos      float64        `json:"ingresos"`
	Egresos       float64        `json:"egresos"`
	Esperado      float64        `json:"esperado"`
	MontoContado  *float64       `json:"monto_contado"`
	Diferencia    *float64       `json:"diferencia"`
	Observacion   *string        `json:"observacion"`
	Movimientos   []movimiento   `json:"movimientos"`
}

func nombre(u *models.User) *string {
	if u == nil {
		return nil
	}

	return &u.Name
}

func fecha(t *time.Time) *string {
	if t == nil {
		return nil
	}
	texto := t.Format(respuesta.FechaHora)

	return &texto
}

func presentar(e *caja.Estado) turno {
	c := e.Caja
	s := turno{
		ID: c.ID, Abierta: c.Abierta != nil && *c.Abierta, AbiertaEl: c.AbiertaEl.Format(respuesta.FechaHora),
		AbiertaPor: nombre(c.Abrio), CerradaEl: fecha(c.CerradaEl), CerradaPor: nombre(c.Cerro),
		MontoApertura: c.MontoApertura, Cobros: e.Cobros, Ingresos: e.Ingresos, Egresos: e.Egresos,
		Esperado: e.Esperado, MontoContado: c.MontoContado, Diferencia: c.Diferencia, Observacion: c.Observacion,
		Movimientos: []movimiento{},
	}
	for _, m := range c.Movimientos {
		s.Movimientos = append(s.Movimientos, movimiento{
			ID: m.ID, Tipo: m.Tipo, Monto: m.Monto, Motivo: m.Motivo, Fecha: m.Fecha.Format(respuesta.FechaHora),
			Usuario: nombre(m.Usuario), Automatico: m.Automatico, Anulado: m.AnuladoEl != nil,
		})
	}

	return s
}

func responder(estado *caja.Estado, err error) *web.Response {
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(presentar(estado))
}

// Actual es la caja abierta; data es null si está cerrada.
func Actual(r *web.Request) *web.Response {
	estado, err := caja.Actual(r, models.CurrentUser(r))
	if err != nil {
		return web.Fail(err)
	}
	if estado == nil {
		return respuesta.Data(nil)
	}

	return respuesta.Data(presentar(estado))
}

type AbrirForm struct {
	MontoApertura *float64 `json:"monto_apertura"`
}

func (f *AbrirForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.MontoApertura, rule.Required, rule.Min(0.0), rule.Max(9999999.0)).Label("monto de apertura"),
	)
}

func Abrir(r *web.Request) *web.Response {
	form, err := r.Validate[AbrirForm]()
	if err != nil {
		return web.Fail(err)
	}
	estado, err := caja.Abrir(r, models.CurrentUser(r), *form.MontoApertura)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(presentar(estado)).WithStatus(http.StatusCreated)
}

type MovimientoForm struct {
	CajaID            *int64   `json:"caja_id"`
	Tipo              string   `json:"tipo"`
	Monto             *float64 `json:"monto"`
	Motivo            string   `json:"motivo"`
	ReferenciaExterna *string  `json:"referencia_externa"`
}

func (f *MovimientoForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.CajaID, rule.Required).Label("caja"),
		rule.Field(&f.Tipo, rule.Required, rule.In(models.Ingreso, models.Egreso)).Label("tipo"),
		rule.Field(&f.Monto, rule.Required,
			rule.Message(rule.Min(0.000001), "El campo monto debe ser mayor que 0."),
			rule.Max(9999999.0)).Label("monto"),
		rule.Field(&f.Motivo, rule.Required, rule.Max(150)).Label("motivo"),
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
	)
}

func Mover(r *web.Request) *web.Response {
	form, err := r.Validate[MovimientoForm]()
	if err != nil {
		return web.Fail(err)
	}
	m := caja.Movimiento{CajaID: *form.CajaID, Tipo: form.Tipo, Monto: *form.Monto, Motivo: strings.TrimSpace(form.Motivo)}
	if form.ReferenciaExterna != nil {
		m.Referencia = *form.ReferenciaExterna
	}

	return responder(caja.Mover(r, models.CurrentUser(r), m))
}

type CerrarForm struct {
	CajaID       *int64   `json:"caja_id"`
	MontoContado *float64 `json:"monto_contado"`
	Observacion  *string  `json:"observacion"`
}

func (f *CerrarForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.CajaID, rule.Required).Label("caja"),
		rule.Field(&f.MontoContado, rule.Required, rule.Min(0.0), rule.Max(9999999.0)).Label("monto contado"),
		rule.Field(&f.Observacion, rule.Max(255)).Label("observación"),
	)
}

func Cerrar(r *web.Request) *web.Response {
	form, err := r.Validate[CerrarForm]()
	if err != nil {
		return web.Fail(err)
	}

	return responder(caja.Cerrar(r, models.CurrentUser(r), *form.CajaID, *form.MontoContado, form.Observacion))
}

func AnularMovimiento(r *web.Request) *web.Response {
	m, err := inquilino.DeRuta[models.CajaMovimiento](r, "movimiento")
	if err != nil {
		return web.Fail(err)
	}

	return responder(caja.AnularMovimiento(r, models.CurrentUser(r), m.ID))
}

func Show(r *web.Request) *web.Response {
	c, err := inquilino.DeRuta[models.Caja](r, "caja")
	if err != nil {
		return web.Fail(err)
	}

	return responder(caja.Calcular(r, c))
}

type Filtro struct {
	PorPagina *int `json:"por_pagina"`
}

func (f *Filtro) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.PorPagina, rule.Between(1, 100)).Label("por pagina"))
}

// Lo justo para el historial.
type cerrada struct {
	ID           int64    `json:"id"`
	AbiertaEl    string   `json:"abierta_el"`
	CerradaEl    *string  `json:"cerrada_el"`
	CerradaPor   *string  `json:"cerrada_por"`
	Esperado     *float64 `json:"esperado"`
	MontoContado *float64 `json:"monto_contado"`
	Diferencia   *float64 `json:"diferencia"`
}

// Index son los turnos cerrados.
func Index(r *web.Request) *web.Response {
	filtro, err := respuesta.Filtros[Filtro](r)
	if err != nil {
		return web.Fail(err)
	}
	por := 20
	if filtro.PorPagina != nil {
		por = *filtro.PorPagina
	}
	pagina, err := inquilino.Consulta[models.Caja](r).WhereNull("abierta").With("cerro").OrderByDesc("id").
		Paginate(r, r.Page(por))
	if err != nil {
		return web.Fail(err)
	}
	var filas []cerrada
	for _, c := range pagina.Items() {
		filas = append(filas, cerrada{
			ID: c.ID, AbiertaEl: c.AbiertaEl.Format(respuesta.FechaHora), CerradaEl: fecha(c.CerradaEl),
			CerradaPor: nombre(c.Cerro), Esperado: c.MontoEsperado, MontoContado: c.MontoContado,
			Diferencia: c.Diferencia,
		})
	}

	return respuesta.Pagina(pagina, filas, nil)
}
