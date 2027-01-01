package routes

import (
	"strconv"

	"go.laravel.com/routing"
	"go.laravel.com/web"

	"app/models"
)

// Channels son los canales de tiempo real. Se autorizan en
// /api/broadcasting/auth, con el mismo token que el resto de la API.
func Channels(channel *routing.Channels) {
	// Una bodega solo puede escuchar el suyo.
	channel.Private("empresa.{empresa}", func(r *web.Request, usuario *models.User) (bool, error) {
		return usuario.EmpresaID != nil && strconv.FormatInt(*usuario.EmpresaID, 10) == r.PathValue("empresa"), nil
	})
}
