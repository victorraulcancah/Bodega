package feature_test

import (
	"net/http"
	"testing"

	"go.laravel.com/date"
	"go.laravel.com/hash"
	"go.laravel.com/httpclienttest"
	"go.laravel.com/laraveltest"
	"go.laravel.com/model"

	"app/acceso"
	"app/models"
	"app/tests"
)

func admin(t *testing.T, c *laraveltest.Client) *laraveltest.Client {
	t.Helper()

	return c.WithToken(token(t, c, usuario(t, c, nil, models.SuperAdmin)))
}

func nuevaBodega(cambios json) json {
	datos := json{
		"nombre": "Bodega Rosita", "ruc": "20123456789",
		"dueno":       json{"name": "Rosa", "email": " ROSA@bodega.test ", "password": "clave-segura"},
		"suscripcion": json{"meses": 1, "monto": 50},
	}
	for clave, valor := range cambios {
		datos[clave] = valor
	}

	return datos
}

func TestElPanelRegistraEditaYRenuevaBodegas(t *testing.T) {
	c := tests.New(t)
	panel := admin(t, c)
	hoy := date.Today(c.Context())

	id := panel.PostJSON("/api/admin/empresas", nuevaBodega(nil)).
		AssertCreated().
		AssertJSONPath("data.situacion", "vigente").
		AssertJSONPath("data.plan", "minimarket").
		AssertJSONPath("data.vence_el", hoy.AddMonths(1).AddDays(-1).String()).
		AssertJSONPath("data.dueno.email", "rosa@bodega.test").
		JSON[conID]().Data.ID
	url := ruta("/api/admin/empresas/%d", id)

	panel.PostJSON("/api/admin/empresas", json{}).
		AssertInvalid("nombre", "dueno", "dueno.name", "dueno.email", "dueno.password", "suscripcion.meses", "suscripcion.monto")
	panel.GetJSON("/api/admin/empresas/999999").AssertNotFound().
		AssertJSONPath("message", "No se encontró lo que buscas.")
	panel.PostJSON("/api/admin/empresas", nuevaBodega(json{"suscripcion": json{"meses": 0, "monto": 1}})).
		AssertInvalid("ruc", "dueno.email", "suscripcion.meses")
	panel.GetJSON("/api/admin/empresas").AssertJSONPath("meta.total", 1).AssertJSONPath("data.0.nombre", "Bodega Rosita")
	panel.GetJSON(url).AssertJSONPath("data.uso_plan.uso.usuarios", 1).AssertJSONPath("data.uso_plan.limites.usuarios", 8)

	cambio := json{"nombre": "Bodega Rosa", "ruc": "20123456789"}
	panel.PutJSON(url, cambio).AssertOK().AssertJSONPath("data.nombre", "Bodega Rosa")
	// La contraseña vacía deja la que tenía.
	panel.PutJSON(url, con(cambio, "dueno", json{"name": "Rosa M", "email": "rosa2@bodega.test", "password": ""})).
		AssertOK().AssertJSONPath("data.dueno.email", "rosa2@bodega.test")
	dueno, err := model.Query[models.User]().WhereEq("email", "rosa2@bodega.test").First(c.Context())
	if err != nil {
		t.Fatal(err)
	}
	if !hash.Check("clave-segura", dueno.Password) {
		t.Fatal("la contraseña cambió")
	}
	usuario(t, c, nil, models.SuperAdmin, func(u *models.User) { u.Email = "ocupado@bodega.test" })
	panel.PutJSON(url, con(cambio, "dueno", json{"name": "Rosa", "email": "ocupado@bodega.test"})).AssertInvalid("dueno.email")
	panel.PutJSON(url, con(cambio, "dueno", json{"name": "Rosa", "email": "r@bodega.test", "password": "corta"})).
		AssertInvalid("dueno.password")

	inicio := hoy.AddMonths(1)
	panel.PostJSON(url+"/suscripciones", json{"meses": 2, "monto": 90}).AssertCreated().
		AssertJSONPath("data.fecha_inicio", inicio.String()).
		AssertJSONPath("data.fecha_fin", inicio.AddMonths(2).AddDays(-1).String()).
		AssertJSONPath("data.monto", 90)
	panel.GetJSON(url+"/suscripciones").AssertJSONCount("data", 2)

	panel.PatchJSON(url+"/estado", json{"estado": "suspendida"}).AssertOK().AssertJSONPath("data.situacion", "suspendida")
}

func TestElPanelResumePorSituacion(t *testing.T) {
	c := tests.New(t)
	panel := admin(t, c)
	nombrada := func(nombre string) func(*models.Empresa) {
		return func(e *models.Empresa) { e.Nombre = nombre }
	}
	bodega(t, c, -10, 60, nombrada("Al dia"))
	bodega(t, c, -10, 3, nombrada("Por vencer"))
	bodega(t, c, -60, -1, nombrada("Vencida"))
	bodega(t, c, -1, 30, nombrada("Suspendida"), func(e *models.Empresa) { e.Estado = models.EmpresaSuspendida })

	panel.GetJSON("/api/admin/empresas/resumen").
		AssertExactJSON(json{"data": json{"total": 4, "vigente": 1, "por_vencer": 1, "vencida": 1, "suspendida": 1}})
	for situacion, nombre := range map[string]string{
		"vigente": "Al dia", "por_vencer": "Por vencer", "vencida": "Vencida", "suspendida": "Suspendida",
	} {
		panel.GetJSON("/api/admin/empresas?situacion="+situacion).
			AssertJSONCount("data", 1).
			AssertJSONPath("data.0.nombre", nombre).
			AssertJSONPath("data.0.situacion", situacion)
	}
	panel.GetJSON("/api/admin/empresas?buscar=venc").AssertJSONCount("data", 2)
}

func TestSoloElProveedorUsaElPanel(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	dueno := token(t, c, usuario(t, c, &empresa, models.Dueno))
	proveedor := token(t, c, usuario(t, c, nil, models.SuperAdmin))

	c.Get("/").AssertRedirect("/admin")
	c.Get("/admin").AssertRedirect("/login")
	c.Get("/login").AssertOK().AssertInertia("Auth/Login")

	conCookie := c.WithCookie(acceso.Cookie, proveedor)
	conCookie.Get("/admin").AssertOK().AssertInertia("Admin/Empresas/Index")
	conCookie.Get("/admin/empresas/7").AssertOK().AssertInertia("Admin/Empresas/Show").AssertProp("empresaId", 7)
	conCookie.Get("/login").AssertRedirect("/admin")
	conCookie.GetJSON("/api/admin/empresas").AssertOK()
	// Con la cookie, un cambio sin la cabecera del panel se rechaza.
	conCookie.PatchJSON(ruta("/api/admin/empresas/%d/estado", empresa.ID), json{"estado": "suspendida"}).AssertForbidden()
	conCookie.WithHeader("X-Requested-With", "XMLHttpRequest").
		PatchJSON(ruta("/api/admin/empresas/%d/estado", empresa.ID), json{"estado": "activa"}).AssertOK()

	c.WithToken(dueno).GetJSON("/api/admin/empresas").AssertForbidden()
	c.WithCookie(acceso.Cookie, dueno).Get("/admin").AssertForbidden()
}

func TestLaConsultaDeDocumentos(t *testing.T) {
	c := tests.New(t, laraveltest.Env(map[string]string{"APISPERU_TOKEN": "clave-de-prueba"}))
	api := httpclienttest.New(c).
		Respond("dniruc.apisperu.com/api/v1/ruc/20100000001*", httpclienttest.JSON(map[string]string{
			"razonSocial": "DISTRIBUIDORA PRUEBA SAC", "nombreComercial": "-", "ubigeo": "150101",
		})).
		Respond("dniruc.apisperu.com/api/v1/dni/00000001*", httpclienttest.JSON(map[string]string{
			"nombres": "ANA", "apellidoPaterno": "PRUEBA", "apellidoMaterno": "DEMO",
		})).
		Respond("*", httpclienttest.Status(http.StatusInternalServerError))
	empresa := bodega(t, c, -10, 30)
	dueno := c.WithToken(token(t, c, usuario(t, c, &empresa, models.Dueno)))

	for range 2 {
		res := dueno.GetJSON("/api/documentos/20100000001").AssertOK().
			AssertJSONPath("data.tipo", "RUC").
			AssertJSONPath("data.nombre", "DISTRIBUIDORA PRUEBA SAC").
			AssertJSONPath("data.nombre_comercial", nil).
			AssertJSONPath("data.ubigeo", "150101")
		res.AssertJSONMissing("clave-de-prueba")
	}
	api.AssertSentCount(1)
	dueno.GetJSON("/api/documentos/00000001").AssertJSONPath("data.nombre", "ANA PRUEBA DEMO")
	dueno.GetJSON("/api/documentos/00000002").AssertInvalidMessage("numero",
		"La consulta no está disponible ahora. Escribe los datos a mano.")
	dueno.GetJSON("/api/documentos/123").AssertInvalid("numero")
	dueno.GetJSON("/api/admin/documentos/20100000001").AssertForbidden()
	dueno.GetJSON("/api/plan").AssertOK().AssertJSONPath("data.uso.consultas_mes", 2)
}
