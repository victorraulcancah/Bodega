// Package planbodega responde el plan de la bodega de quien ingresa.
package planbodega

import (
	"net/http"

	"go.laravel.com/web"

	"app/acceso"
	"app/models"
	"app/plan"
	"app/respuesta"
)

func Show(r *web.Request) *web.Response {
	empresa, err := acceso.Empresa(r, models.CurrentUser(r))
	if err != nil {
		return web.Fail(err)
	}
	if empresa == nil {
		return web.Abort(http.StatusNotFound)
	}
	resumen, err := plan.De(r, empresa)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(resumen)
}
