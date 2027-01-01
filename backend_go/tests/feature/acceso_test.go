package feature_test

import (
	"testing"
	"time"

	"app/models"
	"app/tests"
)

func TestUnDuenoConAlquilerVigenteIniciaSesion(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	u := usuario(t, c, &empresa, models.Dueno)

	entrar(c, u.Email, "password").AssertOK().
		AssertJSONPath("tipo", "Bearer").
		AssertJSONPath("expira_en", 3600).
		AssertJSONPath("usuario.rol_nombre", "Dueño").
		AssertJSONPath("usuario.empresa.situacion", "vigente").
		AssertJSONPath("usuario.empresa.dias_restantes", 30).
		AssertJSONPath("usuario.empresa.dueno.email", u.Email)

	c.WithToken(token(t, c, u)).GetJSON("/api/auth/me").AssertOK().AssertJSONPath("data.email", u.Email)
}

func TestElCorreoNoDistingueMayusculas(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	usuario(t, c, &empresa, models.Dueno, func(u *models.User) { u.Email = "dueno@bodega.test" })

	entrar(c, " Dueno@Bodega.test ", "password").AssertOK()
}

func TestCredencialesIncorrectas(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	u := usuario(t, c, &empresa, models.Dueno)

	entrar(c, u.Email, "otra-clave").AssertUnprocessable().
		AssertJSONPath("errors.email.0", "El correo o la contraseña no son correctos.")
	c.PostJSON("/api/auth/login", map[string]any{}).AssertUnprocessable().
		AssertJSONPath("errors.email.0", "El campo correo es obligatorio.").
		AssertJSONPath("errors.password.0", "El campo contraseña es obligatorio.")
}

func TestQuienNoDebeEntrar(t *testing.T) {
	c := tests.New(t)
	vencida, porVenir, ultimoDia := bodega(t, c, -40, -1), bodega(t, c, 1, 30), bodega(t, c, -30, 0)
	suspendida := bodega(t, c, -10, 30, func(e *models.Empresa) { e.Estado = models.EmpresaSuspendida })
	activa := bodega(t, c, -10, 30)

	entrar(c, usuario(t, c, &vencida, models.Dueno).Email, "password").
		AssertForbidden().AssertJSONPath("codigo", "suscripcion_vencida")
	entrar(c, usuario(t, c, &porVenir, models.Dueno).Email, "password").
		AssertForbidden().AssertJSONPath("codigo", "suscripcion_vencida")
	entrar(c, usuario(t, c, &ultimoDia, models.Dueno).Email, "password").
		AssertOK().AssertJSONPath("usuario.empresa.situacion", "por_vencer")
	entrar(c, usuario(t, c, &suspendida, models.Dueno).Email, "password").
		AssertForbidden().AssertJSONPath("codigo", "empresa_suspendida")

	no := false
	inactivo := usuario(t, c, &activa, models.Dueno, func(u *models.User) { u.Activo = &no })
	entrar(c, inactivo.Email, "password").AssertForbidden().AssertJSONPath("codigo", "usuario_inactivo")
}

func TestElTokenSeRenuevaYElAnteriorDejaDeServir(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	viejo := token(t, c, usuario(t, c, &empresa, models.Dueno))

	// Ya vencido, pero dentro del plazo de renovación.
	c.Travel(2 * time.Hour)
	c.WithToken(viejo).GetJSON("/api/auth/me").AssertUnauthorized().AssertJSONPath("message", "Unauthenticated.")

	nuevo := c.WithToken(viejo).PostJSON("/api/auth/refresh", nil).AssertOK().JSON[conToken]()

	c.WithToken(nuevo.Token).GetJSON("/api/auth/me").AssertOK()
	c.WithToken(viejo).PostJSON("/api/auth/refresh", nil).AssertUnauthorized()
}

func TestAlVencerSeCortaUnaSesionAbiertaYAunPuedeSalir(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -5, 2)
	abierto := token(t, c, usuario(t, c, &empresa, models.Dueno))

	c.Travel(3 * 24 * time.Hour)
	c.WithToken(abierto).PostJSON("/api/auth/refresh", nil).
		AssertForbidden().AssertJSONPath("codigo", "suscripcion_vencida")
	c.WithToken(abierto).PostJSON("/api/auth/logout", nil).AssertNoContent()
	c.WithToken(abierto).PostJSON("/api/auth/refresh", nil).AssertUnauthorized()
}

func TestSalirAnulaElToken(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	abierto := token(t, c, usuario(t, c, &empresa, models.Dueno))

	c.WithToken(abierto).PostJSON("/api/auth/logout", nil).AssertNoContent()
	c.WithToken(abierto).GetJSON("/api/auth/me").AssertUnauthorized()
}

func TestSinSesionResponde401AunqueNoPidaJSON(t *testing.T) {
	tests.New(t).Get("/api/auth/me").AssertUnauthorized()
}

func TestElPanelEsSoloDelAdministradorYUsaCookie(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	dueno := usuario(t, c, &empresa, models.Dueno)
	admin := usuario(t, c, nil, models.SuperAdmin)

	c.PostJSON("/api/auth/login", map[string]any{"email": dueno.Email, "password": "password", "panel": true}).
		AssertForbidden().AssertJSONPath("codigo", "solo_administrador")

	c.PostJSON("/api/auth/login", map[string]any{"email": admin.Email, "password": "password", "panel": true}).
		AssertOK().AssertCookiePresent("token").AssertJSONMissingPath("token")

	// Con la cookie, un cambio sin la cabecera del panel se rechaza.
	c.GetJSON("/api/auth/me").AssertOK()
	c.PutJSON("/api/auth/perfil", map[string]any{"name": "Otro"}).AssertForbidden()
}

func TestCambiarNombreYContrasena(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	u := usuario(t, c, &empresa, models.Dueno)
	sesion := c.WithToken(token(t, c, u))

	sesion.PutJSON("/api/auth/perfil", map[string]any{"name": "  Rosa  "}).AssertOK().AssertJSONPath("data.name", "Rosa")
	sesion.GetJSON("/api/auth/me").AssertOK().AssertJSONPath("data.name", "Rosa")
	sesion.PutJSON("/api/auth/password", map[string]any{"actual": "no-es", "password": "nueva-clave-1"}).
		AssertUnprocessable().AssertJSONPath("errors.actual.0", "La contraseña actual no es correcta.")
	sesion.PutJSON("/api/auth/password", map[string]any{"actual": "password", "password": "corta"}).
		AssertUnprocessable().AssertJSONPath("errors.password.0", "La contraseña nueva debe tener al menos 8 caracteres.")
	sesion.PutJSON("/api/auth/password", map[string]any{"actual": "password", "password": "nueva-clave-1"}).AssertNoContent()

	entrar(c, u.Email, "nueva-clave-1").AssertOK()
}
