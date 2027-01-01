package routes

import (
	"go.laravel.com/auth"
	"go.laravel.com/config"
	"go.laravel.com/middleware"
	"go.laravel.com/routing"
	"go.laravel.com/web"

	"app/acceso"
	"app/avisos"
	"app/handlers/asistente"
	"app/handlers/caja"
	"app/handlers/clasificaciones"
	"app/handlers/compras"
	"app/handlers/comprobantes"
	"app/handlers/consulta"
	"app/handlers/contactos"
	"app/handlers/credito"
	"app/handlers/cuentas"
	"app/handlers/empresas"
	"app/handlers/mediospago"
	"app/handlers/planbodega"
	"app/handlers/productos"
	"app/handlers/reportes"
	"app/handlers/roles"
	"app/handlers/sesion"
	"app/handlers/tiemporeal"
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
		canales := &routing.Channels{}
		Channels(canales)
		route.Middleware(auth.Via(acceso.Usuario), web.MiddlewareFunc(acceso.Vigente), web.MiddlewareFunc(avisos.Cambios)).Group(func(route *routing.Router) {
			// Tiempo real: dónde conectarse y el permiso para el canal.
			route.Get("/tiempo-real", tiemporeal.Show)
			route.Post("/broadcasting/auth", canales.Authorize)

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
			// Quien vende imprime lo que acaba de cobrar. Con "pdf" fijo chocaría
			// con /ventas/de-cliente/{contacto}.
			route.Get("/ventas/{venta}/{seccion}", ventas.Pdf).
				Where("seccion", routing.In("pdf")).Middleware(permiso("ventas.ver", "ventas.crear"))
			route.Middleware(permiso("ventas.crear")).Group(func(route *routing.Router) {
				route.Post("/ventas", ventas.Store).Middleware(middleware.ThrottlePerMinute(120))
				route.Post("/ventas/cotizar", ventas.Cotizar)
			})
			route.Post("/ventas/{venta}/anular", ventas.Anular).Middleware(permiso("ventas.anular"))
			route.Middleware(permiso("ventas.editar")).Group(func(route *routing.Router) {
				route.Put("/ventas/{venta}", ventas.Update)
				route.Post("/ventas/{venta}/cotizar", ventas.CotizarCorreccion)
			})

			// Boleta o factura de una venta que quedó como nota de venta.
			route.Post("/ventas/{venta}/comprobante", ventas.EmitirComprobante).
				Middleware(permiso("comprobantes.emitir"), middleware.ThrottlePerMinute(60))

			// Datos SUNAT, certificado y series: solo el dueño.
			route.Middleware(acceso.Rol{Tipos: []string{models.Dueno}}).Group(func(route *routing.Router) {
				route.Get("/facturacion/ubigeos", comprobantes.Ubigeos)
				route.Get("/facturacion/configuracion", comprobantes.Configuracion)
				route.Post("/facturacion/configuracion", comprobantes.Guardar)
				route.Get("/facturacion/series", comprobantes.Series)
				route.Post("/facturacion/series", comprobantes.GuardarSerie)
			})
			// Quien emite también imprime lo que acaba de emitir.
			route.Get("/comprobantes/{comprobante}/pdf", comprobantes.Pdf).
				Middleware(permiso("comprobantes.ver", "comprobantes.emitir"))
			// Emisión y consulta. Cada empresa ve solo lo suyo.
			route.Get("/facturacion/catalogos", comprobantes.Catalogos).
				Middleware(permiso("comprobantes.ver", "comprobantes.emitir"))
			route.Middleware(permiso("comprobantes.ver")).Group(func(route *routing.Router) {
				route.Get("/comprobantes", comprobantes.Index)
				route.Get("/comprobantes/{comprobante}", comprobantes.Show)
				route.Get("/comprobantes/{comprobante}/xml", comprobantes.Xml)
				route.Get("/comprobantes/{comprobante}/cdr", comprobantes.Cdr)
			})
			route.Middleware(permiso("comprobantes.emitir")).Group(func(route *routing.Router) {
				route.Post("/comprobantes", comprobantes.Store).Middleware(middleware.ThrottlePerMinute(60))
				route.Post("/comprobantes/{comprobante}/enviar", comprobantes.Enviar).Middleware(middleware.ThrottlePerMinute(30))
				route.Post("/notas", comprobantes.StoreNota).Middleware(middleware.ThrottlePerMinute(60))
			})

			// Clientes y proveedores. Quien vende o compra necesita verlos.
			for _, c := range []struct {
				ruta, tipo string
				lectura    []string
			}{
				{"clientes", models.Cliente, []string{"clientes.ver", "ventas.crear", "cuentas-por-cobrar.ver"}},
				{"proveedores", models.Proveedor, []string{"proveedores.ver", "compras.crear", "cuentas-por-pagar.ver"}},
			} {
				acciones := contactos.De(c.tipo)
				route.Get("/"+c.ruta, acciones.Index).Middleware(permiso(c.lectura...))
				route.Middleware(permiso(c.ruta + ".crear")).Group(func(route *routing.Router) {
					route.Post("/"+c.ruta, acciones.Store)
					route.Put("/"+c.ruta+"/{contacto}", acciones.Update)
					route.Delete("/"+c.ruta+"/{contacto}", acciones.Destroy)
				})
			}

			// Compras.
			route.Middleware(permiso("compras.ver")).Group(func(route *routing.Router) {
				route.Get("/compras", compras.Index)
				route.Get("/compras/{compra}", compras.Show)
			})
			route.Middleware(permiso("compras.crear")).Group(func(route *routing.Router) {
				route.Post("/compras", compras.Store).Middleware(middleware.ThrottlePerMinute(60))
				route.Post("/compras/cotizar", compras.Cotizar)
				route.Post("/compras/{compra}/recibir", compras.Recibir)
				route.Post("/compras/{compra}/finalizar", compras.Finalizar)
			})
			route.Middleware(permiso("compras.anular")).Group(func(route *routing.Router) {
				route.Post("/compras/{compra}/anular", compras.Anular)
				route.Post("/compras/{compra}/devolver", compras.Devolver)
				route.Post("/compras/{compra}/reembolso", compras.Reembolso)
			})

			// Estado de cuenta, anticipos y línea de crédito de un cliente.
			route.Middleware(acceso.Funcion{Nombre: "credito"}).Group(func(route *routing.Router) {
				route.Get("/clientes/{contacto}/estado-de-cuenta", credito.Estado).Middleware(permiso("cuentas-por-cobrar.ver"))
				route.Get("/clientes/{contacto}/estado-de-cuenta/pdf", credito.Pdf).Middleware(permiso("cuentas-por-cobrar.ver"))
				route.Put("/clientes/{contacto}/linea-de-credito", credito.Linea).Middleware(permiso("cuentas-por-cobrar.credito"))
				route.Post("/clientes/{contacto}/anticipos", credito.Anticipar).Middleware(permiso("cuentas-por-cobrar.cobrar"))
				route.Post("/clientes/{contacto}/devoluciones", credito.Devolver).Middleware(permiso("cuentas-por-cobrar.cobrar"))
			})

			// Cuentas por cobrar y por pagar.
			route.Get("/cuentas-por-cobrar", cuentas.PorCobrar).Middleware(permiso("cuentas-por-cobrar.ver"))
			route.Post("/cuentas-por-cobrar/cobros", cuentas.Cobrar).Middleware(permiso("cuentas-por-cobrar.cobrar"))
			route.Get("/cuentas-por-pagar", cuentas.PorPagar).Middleware(permiso("cuentas-por-pagar.ver"))
			route.Middleware(permiso("cuentas-por-pagar.pagar")).Group(func(route *routing.Router) {
				route.Post("/cuentas-por-pagar/pagos", cuentas.Pagar)
				route.Post("/cuentas-por-pagar/deudas", cuentas.CrearDeuda)
				route.Delete("/cuentas-por-pagar/deudas/{deuda}", cuentas.AnularDeuda)
			})
			// El permiso depende de si es un cobro o un pago: lo revisa el servicio.
			route.Put("/abonos/{abono}", cuentas.EditarAbono)
			route.Post("/abonos/{abono}/anular", cuentas.AnularAbono)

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
			// Contesta según los permisos de quien pregunta.
			route.Get("/asistente", asistente.Show).Middleware(middleware.ThrottlePerMinute(60))
			route.Get("/reportes/ganancias", reportes.Ganancias).Middleware(permiso("ganancias.ver"))
			route.Get("/reportes/dashboard", reportes.Dashboard).Middleware(permiso("dashboard.ver"))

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
