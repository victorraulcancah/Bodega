// Package respuesta arma el JSON con la forma que ya esperan la app y la web.
package respuesta

import (
	"encoding/json"

	"go.laravel.com/pagination"
	"go.laravel.com/web"
)

// Formato de las fechas con hora.
const FechaHora = "2006-01-02 15:04:05"

// Data responde {"data": ...}.
func Data(v any) *web.Response {
	return web.JSON(map[string]any{"data": v})
}

// Pagina responde {"data", "links", "meta"} y lo que se añada.
func Pagina[T, U any](p *pagination.Paginator[T], filas []U, extra map[string]any) *web.Response {
	p = p.WithQueryString()
	if filas == nil {
		filas = []U{}
	}

	var plano struct {
		CurrentPage  int     `json:"current_page"`
		FirstPageURL string  `json:"first_page_url"`
		From         *int    `json:"from"`
		LastPage     int     `json:"last_page"`
		LastPageURL  string  `json:"last_page_url"`
		Links        []any   `json:"links"`
		NextPageURL  *string `json:"next_page_url"`
		Path         string  `json:"path"`
		PerPage      int     `json:"per_page"`
		PrevPageURL  *string `json:"prev_page_url"`
		To           *int    `json:"to"`
		Total        int     `json:"total"`
	}
	crudo, err := json.Marshal(p)
	if err != nil {
		return web.Fail(err)
	}
	if err := json.Unmarshal(crudo, &plano); err != nil {
		return web.Fail(err)
	}

	cuerpo := map[string]any{
		"data": filas,
		"links": map[string]any{
			"first": plano.FirstPageURL, "last": plano.LastPageURL,
			"prev": plano.PrevPageURL, "next": plano.NextPageURL,
		},
		"meta": map[string]any{
			"current_page": plano.CurrentPage, "from": plano.From, "last_page": plano.LastPage,
			"links": plano.Links, "path": plano.Path, "per_page": plano.PerPage, "to": plano.To,
			"total": plano.Total,
		},
	}
	for clave, valor := range extra {
		cuerpo[clave] = valor
	}

	return web.JSON(cuerpo)
}
