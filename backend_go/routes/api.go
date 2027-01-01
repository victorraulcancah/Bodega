package routes

import (
	"go.laravel.com/auth"
	"go.laravel.com/config"
	"go.laravel.com/middleware"
	"go.laravel.com/routing"
	"go.laravel.com/web"

	"app/acceso"
	"app/handlers/caja"
	"app/handlers/clasificaciones"
	"app/handlers/consulta"
	"app/handlers/empresas"
	"app/handlers/mediospago"
	"app/handlers/planbodega"
	"app/handlers/productos"
	"app/handlers/roles"
	"app/handlers/sesion"
	"app/handlers/usuarios"
	"app/handlers/ventas"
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

			permiso := func(alguno ...string) acceso.Permiso { return acceso.Permiso{Alguno: alguno} }

			// Catálogo: lo consulta quien lo ve, quien vende o quien compra.
			route.Middleware(permiso("productos.ver", "ventas.crear", "compras.crear", "almacen.ver", "lista-de-precios.ver", "kardex.ver")).Group(func(route *routing.Router) {
				route.Get("/clasificaciones", clasificaciones.Index)
				route.Get("/productos", productos.Index)
				route.Get("/productos/codigo/{codigo}", productos.PorCodigo)
				route.Get("/productos/{producto}", productos.Show)
			})
			// Con "movimientos" fijo chocaría con /productos/codigo/{codigo}.
			route.Get("/productos/{producto}/{seccion}", productos.Movimientos).
				Where("seccion", routing.In("movimientos")).Middleware(permiso("kardex.ver"))
			route.Middleware(permiso("productos.crear")).Group(func(route *routing.Router) {
				route.Post("/clasificaciones", clasificaciones.Store)
				route.Post("/productos", productos.Store)
				route.Put("/presentaciones/{presentacion}/codigo", productos.AsignarCodigo)
			})
			route.Middleware(permiso("productos.editar")).Group(func(route *routing.Router) {
				route.Put("/productos/{producto}", productos.Update)
				route.Delete("/productos/{producto}", productos.Destroy)
				route.Put("/clasificaciones/{clasificacion}", clasificaciones.Update)
				route.Delete("/clasificaciones/{clasificacion}", clasificaciones.Destroy)
			})

			// Almacén, kárdex y precios.
			route.Put("/presentaciones/{presentacion}/precio", productos.Precio).
				Middleware(permiso("lista-de-precios.editar", "productos.editar"))
			route.Get("/almacen/resumen", productos.Almacen).Middleware(permiso("almacen.ver"))
			route.Post("/productos/{producto}/ajustes", productos.Ajustar).Middleware(permiso("almacen.ajustar"))
			route.Get("/movimientos", productos.Kardex).Middleware(permiso("kardex.ver"))

			// Ventas.
			route.Middleware(permiso("ventas.ver")).Group(func(route *routing.Router) {
				route.Get("/ventas", ventas.Index)
				route.Get("/ventas/de-cliente/{contacto}", ventas.DeCliente)
				route.Get("/ventas/{venta}", ventas.Show)
			})
			route.Middleware(permiso("ventas.crear")).Group(func(route *routing.Router) {
				route.Post("/ventas", ventas.Store).Middleware(middleware.ThrottlePerMinute(120))
				route.Post("/ventas/cotizar", ventas.Cotizar)
			})
			route.Post("/ventas/{venta}/anular", ventas.Anular).Middleware(permiso("ventas.anular"))
			route.Middleware(permiso("ventas.editar")).Group(func(route *routing.Router) {
				route.Put("/ventas/{venta}", ventas.Update)
				route.Post("/ventas/{venta}/cotizar", ventas.CotizarCorreccion)
			})

			// Medios de pago: quien vende necesita la lista; administrarlos pide permiso.
			route.Get("/medios-pago", mediospago.Index).
				Middleware(permiso("metodos-de-pago.ver", "ventas.crear", "compras.crear", "compras.anular"))
			route.Middleware(permiso("metodos-de-pago.crear")).Group(func(route *routing.Router) {
				route.Post("/medios-pago", mediospago.Store)
				route.Put("/medios-pago/{medio}", mediospago.Update)
				route.Delete("/medios-pago/{medio}", mediospago.Destroy)
			})

			// Caja.
			route.Middleware(permiso("caja.ver")).Group(func(route *routing.Router) {
				route.Get("/caja", caja.Actual)
				route.Get("/cajas", caja.Index)
				route.Get("/cajas/{caja}", caja.Show)
			})
			route.Middleware(permiso("caja.abrir")).Group(func(route *routing.Router) {
				route.Post("/caja/abrir", caja.Abrir)
				route.Post("/caja/cerrar", caja.Cerrar)
			})
			route.Post("/caja/movimientos", caja.Mover).Middleware(permiso("caja.movimientos"))
			route.Post("/caja/movimientos/{movimiento}/anular", caja.AnularMovimiento).Middleware(permiso("caja.movimientos"))

			route.Get("/plan", planbodega.Show)

			// Autocompletar por DNI o RUC: para quien registra clientes, proveedores o vende.
			route.Get("/documentos/{numero}", consulta.Show).Middleware(
				permiso("ventas.crear", "comprobantes.emitir", "clientes.crear", "proveedores.crear", "compras.crear"),
				middleware.ThrottlePerMinute(30))

			// El panel del proveedor.
			route.Middleware(acceso.Rol{Tipos: []string{models.SuperAdmin}}).Group(func(route *routing.Router) {
				route.Get("/admin/documentos/{numero}", consulta.Show).Middleware(middleware.ThrottlePerMinute(30))
				route.Get("/admin/empresas/resumen", empresas.Resumen)
				route.Get("/admin/empresas", empresas.Index)
				route.Post("/admin/empresas", empresas.Store)
				route.Get("/admin/empresas/{empresa}", empresas.Show)
				route.Put("/admin/empresas/{empresa}", empresas.Update)
				route.Patch("/admin/empresas/{empresa}", empresas.Update)
				route.Patch("/admin/empresas/{empresa}/estado", empresas.Estado)
				route.Get("/admin/empresas/{empresa}/suscripciones", empresas.Suscripciones)
				route.Post("/admin/empresas/{empresa}/suscripciones", empresas.Renovar)
			})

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
