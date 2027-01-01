package routes

import (
	"go.laravel.com/auth"
	"go.laravel.com/config"
	"go.laravel.com/middleware"
	"go.laravel.com/routing"
	"go.laravel.com/web"

	"app/acceso"
	"app/handlers/roles"
	"app/handlers/sesion"
	"app/handlers/usuarios"
	"app/models"
)

func API(route *routing.Router, cfg *config.Config) {
	route.Middleware(web.MiddlewareFunc(acceso.ProtegerCookie)).Group(func(route *routing.Router) {
		route.Post("/auth/login", sesion.Login).Middleware(middleware.ThrottlePerMinute(6))
		// Sin sesión: sirven también con el token recién vencido.
		route.Post("/auth/refresh", sesion.Refresh).Middleware(middleware.ThrottlePerMinute(30))
		route.Post("/auth/logout", sesion.Logout).Middleware(middleware.ThrottlePerMinute(30))

		// Todo lo demás exige token y acceso vigente.
		route.Middleware(auth.Via(acceso.Usuario), web.MiddlewareFunc(acceso.Vigente)).Group(func(route *routing.Router) {
			route.Get("/auth/me", sesion.Show)
			route.Put("/auth/perfil", sesion.Update)
			route.Put("/auth/password", sesion.Password).Middleware(middleware.ThrottlePerMinute(6))

			// Roles y usuarios de la bodega: solo el dueño reparte permisos.
			route.Middleware(acceso.Rol{Tipos: []string{models.Dueno}}).Group(func(route *routing.Router) {
				route.Get("/permisos", roles.Permisos)
				route.Get("/roles", roles.Index)
				route.Post("/roles", roles.Store)
				route.Put("/roles/{rol}", roles.Update)
				route.Delete("/roles/{rol}", roles.Destroy)
				route.Get("/usuarios", usuarios.Index)
				route.Post("/usuarios", usuarios.Store).Middleware(middleware.ThrottlePerMinute(30))
				route.Put("/usuarios/{usuario}", usuarios.Update)
			})
		})
	})
}
