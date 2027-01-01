// Package reportes atiende las ganancias y la pantalla de inicio.
package reportes

import (
	"go.laravel.com/date"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/falla"
	"app/models"
	"app/reportes"
	"app/respuesta"
)

type Periodo struct {
	Desde *string `json:"desde"`
	Hasta *string `json:"hasta"`
}

func (p *Periodo) Rules() validation.Rules {
	return validation.For(p,
		rule.Field(&p.Desde, rule.DateFormat("2006-01-02")),
		rule.Field(&p.Hasta, rule.DateFormat("2006-01-02")),
	)
}

// Ganancias: sin fechas, el mes en curso.
func Ganancias(r *web.Request) *web.Response {
	periodo, err := respuesta.Filtros[Periodo](r)
	if err != nil {
		return web.Fail(err)
	}
	hoy := date.Today(r).String()
	desde, hasta := hoy[:8]+"01", hoy
	if periodo.Desde != nil {
		desde = *periodo.Desde
	}
	if periodo.Hasta != nil {
		hasta = *periodo.Hasta
		if periodo.Desde != nil && hasta < desde {
			return web.Fail(falla.Campo("hasta", "El campo hasta debe ser una fecha posterior o igual a desde."))
		}
	}
	reporte, err := reportes.DeGanancias(r, desde, hasta)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(reporte)
}

func Dashboard(r *web.Request) *web.Response {
	resumen, err := reportes.Del(r, models.CurrentUser(r))
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(resumen)
}
