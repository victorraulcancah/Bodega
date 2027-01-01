// Package compras atiende las compras.
package compras

import (
	"net/http"

	"go.laravel.com/date"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/acceso"
	"app/compras"
	"app/falla"
	"app/inquilino"
	"app/models"
	"app/respuesta"
)

type Filtro struct {
	Desde      *string `json:"desde"`
	Hasta      *string `json:"hasta"`
	PorRecibir *bool   `json:"por_recibir"`
	PorPagina  *int    `json:"por_pagina"`
}

func (f *Filtro) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Desde, rule.DateFormat("2006-01-02")),
		rule.Field(&f.Hasta, rule.DateFormat("2006-01-02")),
		rule.Field(&f.PorPagina, rule.Between(1, 100)).Label("por pagina"),
	)
}

// Relaciones que lleva una compra al responderse.
var detalle = []string{"lineas.producto", "proveedor", "deuda.abonos", "anulador"}

func Index(r *web.Request) *web.Response {
	filtro, err := respuesta.Filtros[Filtro](r)
	if err != nil {
		return web.Fail(err)
	}
	consulta := inquilino.Consulta[models.Compra](r)
	if filtro.PorRecibir != nil && *filtro.PorRecibir {
		consulta = consulta.WhereNotNull("por_recibir").WhereNull("anulada_el")
	}
	if filtro.Desde != nil {
		consulta = consulta.Where("fecha", ">=", *filtro.Desde+" 00:00:00")
	}
	if filtro.Hasta != nil {
		consulta = consulta.Where("fecha", "<=", *filtro.Hasta+" 23:59:59")
	}
	por := 20
	if filtro.PorPagina != nil {
		por = *filtro.PorPagina
	}
	pagina, err := consulta.With(detalle...).OrderByDesc("id").Paginate(r, r.Page(por))
	if err != nil {
		return web.Fail(err)
	}
	puede, err := permisos(r)
	if err != nil {
		return web.Fail(err)
	}
	var filas []salida
	for _, c := range pagina.Items() {
		filas = append(filas, presentar(&c, puede))
	}

	return respuesta.Pagina(pagina, filas, nil)
}

func responder(r *web.Request, id int64) *web.Response {
	compra, err := inquilino.Buscar[models.Compra](r, id, detalle...)
	if err != nil {
		return web.Fail(err)
	}
	puede, err := permisos(r)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(presentar(compra, puede))
}

func Show(r *web.Request) *web.Response {
	compra, err := inquilino.DeRuta[models.Compra](r, "compra")
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, compra.ID)
}

// Cotizar calcula una compra sin guardarla.
func Cotizar(r *web.Request) *web.Response {
	form, err := validar(r)
	if err != nil {
		return web.Fail(err)
	}
	c, err := compras.Cotizar(r, form.lineas())
	if err != nil {
		return web.Fail(err)
	}
	usuario := models.CurrentUser(r)
	ganancias, err := acceso.Puede(r, usuario, "ganancias.ver")
	if err != nil {
		return web.Fail(err)
	}
	costos, err := acceso.Puede(r, usuario, "ganancias.ver", "compras.crear")
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(presentarCotizacion(c, ganancias, costos))
}

// Store responde 201 si se registró y 200 si la referencia ya existía.
func Store(r *web.Request) *web.Response {
	form, err := validar(r)
	if err != nil {
		return web.Fail(err)
	}
	nueva := compras.Nueva{
		ProveedorID: form.ProveedorID, Credito: si(form.Credito), DeCaja: si(form.DeCaja),
		PorRecibir: si(form.PorRecibir), Lineas: form.lineas(), Pagos: form.pagos(),
	}
	if form.ReferenciaExterna != nil {
		nueva.Referencia = *form.ReferenciaExterna
	}
	if form.Vence != nil {
		vence, err := date.Parse(*form.Vence)
		if err != nil {
			return web.Fail(err)
		}
		if vence.Before(date.Today(r)) {
			return web.Fail(falla.Campo("vence", "El campo vence debe ser una fecha posterior o igual a hoy."))
		}
		nueva.Vence = &vence
	}

	id, creada, err := compras.Registrar(r, models.CurrentUser(r), nueva)
	if err != nil {
		return web.Fail(err)
	}
	if creada {
		return responder(r, id).WithStatus(http.StatusCreated)
	}

	return responder(r, id)
}

// Hace la acción sobre la compra de la ruta y la responde como quedó.
func sobre[F any](r *web.Request, accion func(id int64, form F) error) *web.Response {
	compra, err := inquilino.DeRuta[models.Compra](r, "compra")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[F]()
	if err != nil {
		return web.Fail(err)
	}
	if err := accion(compra.ID, form); err != nil {
		return web.Fail(err)
	}

	return responder(r, compra.ID)
}

func Recibir(r *web.Request) *web.Response {
	return sobre[RecibirForm](r, func(id int64, form RecibirForm) error {
		var llegadas []compras.Llegada
		if form.Lineas != nil {
			indices := []int{}
			for _, l := range form.Lineas {
				indices = append(indices, *l.Indice)
				llegadas = append(llegadas, compras.Llegada{Indice: *l.Indice, Cantidad: *l.Cantidad})
			}
			if err := respuesta.Distintos("lineas", "indice", indices); err != nil {
				return err
			}
		}
		referencia := ""
		if form.ReferenciaExterna != nil {
			referencia = *form.ReferenciaExterna
		}

		return compras.Recibir(r, models.CurrentUser(r), id, referencia, llegadas)
	})
}

func Finalizar(r *web.Request) *web.Response {
	return sobre[FinalizarForm](r, func(id int64, form FinalizarForm) error {
		return compras.Finalizar(r, models.CurrentUser(r), id, form.Motivo, form.Reembolso.reembolso())
	})
}

func Devolver(r *web.Request) *web.Response {
	return sobre[DevolverForm](r, func(id int64, form DevolverForm) error {
		var lineas []compras.LineaADevolver
		var ids []int64
		for _, l := range form.Lineas {
			ids = append(ids, *l.LineaID)
			lineas = append(lineas, compras.LineaADevolver{LineaID: *l.LineaID, Cantidad: *l.Cantidad})
		}
		if err := respuesta.Distintos("lineas", "linea_id", ids); err != nil {
			return err
		}
		referencia := ""
		if form.ReferenciaExterna != nil {
			referencia = *form.ReferenciaExterna
		}

		return compras.Devolver(r, models.CurrentUser(r), id, referencia, form.Motivo, lineas, form.Reembolso.reembolso())
	})
}

func Reembolso(r *web.Request) *web.Response {
	return sobre[ReembolsoForm](r, func(id int64, form ReembolsoForm) error {
		return compras.Reembolsar(r, models.CurrentUser(r), id, *form.reembolso())
	})
}

func Anular(r *web.Request) *web.Response {
	return sobre[AnularForm](r, func(id int64, form AnularForm) error {
		return compras.Anular(r, models.CurrentUser(r), id, form.Motivo)
	})
}
