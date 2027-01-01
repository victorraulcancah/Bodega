// Package asistente contesta las preguntas sobre la bodega.
package asistente

import (
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/asistente"
	"app/models"
	"app/respuesta"
)

type Pregunta struct {
	Pregunta *string `json:"pregunta"`
	Anterior *string `json:"anterior"`
	Pantalla *string `json:"pantalla"`
}

func (p *Pregunta) Rules() validation.Rules {
	return validation.For(p,
		rule.Field(&p.Pregunta, rule.Max(300)),
		rule.Field(&p.Anterior, rule.Max(300)),
		rule.Field(&p.Pantalla, rule.Max(60)),
	)
}

func texto(v *string) string {
	if v == nil {
		return ""
	}

	return *v
}

func Show(r *web.Request) *web.Response {
	p, err := respuesta.Filtros[Pregunta](r)
	if err != nil {
		return web.Fail(err)
	}
	contestado, err := asistente.Responder(r, models.CurrentUser(r), texto(p.Pregunta), texto(p.Anterior), texto(p.Pantalla))
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(contestado)
}
