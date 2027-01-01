package routes

import (
	"net/http"

	"go.laravel.com/auth"
	"go.laravel.com/config"
	"go.laravel.com/routing"
	"go.laravel.com/web"

	"app/acceso"
	"app/handlers/empresas"
	"app/models"
)

// Web solo abre las pantallas. Los datos, el ingreso y los cambios van por la
// API; el token llega en la cookie.
func Web(route *routing.Router, cfg *config.Config) {
	route.Redirect("/", "/admin")
	route.Inertia("/login", "Auth/Login").Name("login").Middleware(web.MiddlewareFunc(acceso.Invitado))

	// Panel del proveedor de la plataforma.
	route.Middleware(auth.Via(acceso.Usuario), web.MiddlewareFunc(acceso.Vigente), acceso.Rol{Tipos: []string{models.SuperAdmin}}).
		Group(func(route *routing.Router) {
			route.Get("/admin", empresas.Pagina)
			route.Get("/admin/empresas/{empresa}", empresas.PaginaDetalle).Where("empresa", routing.Number)
		})

	route.Fallback(func(*web.Request) *web.Response {
		return web.Abort(http.StatusNotFound)
	})
}
