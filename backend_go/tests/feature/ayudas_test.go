package feature_test

import (
	"fmt"
	"sync/atomic"
	"testing"

	"go.laravel.com/date"
	"go.laravel.com/hash"
	"go.laravel.com/laraveltest"
	"go.laravel.com/model"
	"go.laravel.com/numeric"
	"go.laravel.com/webtest"

	"app/models"
)

var serie atomic.Int64

type conToken struct {
	Token string `json:"token"`
}

// bodega crea una con alquiler desde y hasta esos días contados desde hoy.
func bodega(t *testing.T, c *laraveltest.Client, desde, hasta int, cambios ...func(*models.Empresa)) models.Empresa {
	t.Helper()
	empresa := models.Empresa{Nombre: fmt.Sprintf("Bodega %d", serie.Add(1)), Plan: "minimarket", Estado: models.EmpresaActiva}
	for _, cambio := range cambios {
		cambio(&empresa)
	}
	if err := model.Create(c.Context(), &empresa); err != nil {
		t.Fatal(err)
	}
	hoy := date.Today(c.Context())
	err := model.Create(c.Context(), &models.Suscripcion{
		EmpresaID: empresa.ID, FechaInicio: hoy.AddDays(desde), FechaFin: hoy.AddDays(hasta),
		Monto: numeric.MustParse("50"),
	})
	if err != nil {
		t.Fatal(err)
	}

	return empresa
}

func usuario(t *testing.T, c *laraveltest.Client, empresa *models.Empresa, rol string, cambios ...func(*models.User)) models.User {
	t.Helper()
	clave, err := hash.Make(c.Context(), "password")
	if err != nil {
		t.Fatal(err)
	}
	n := serie.Add(1)
	activo := true
	u := models.User{
		Name: fmt.Sprintf("Persona %d", n), Email: fmt.Sprintf("persona%d@bodega.test", n),
		Password: clave, Rol: rol, Activo: &activo,
	}
	if empresa != nil {
		u.EmpresaID = &empresa.ID
	}
	for _, cambio := range cambios {
		cambio(&u)
	}
	if err := model.Create(c.Context(), &u); err != nil {
		t.Fatal(err)
	}

	return u
}

func entrar(c *laraveltest.Client, email, password string) *webtest.Response {
	return c.PostJSON("/api/auth/login", map[string]any{"email": email, "password": password})
}

// token inicia sesión y devuelve el token, como hace la app.
func token(t *testing.T, c *laraveltest.Client, u models.User) string {
	t.Helper()
	salida := entrar(c, u.Email, "password").AssertOK().JSON[conToken]()
	if salida.Token == "" {
		t.Fatal("el login no devolvió token")
	}

	return salida.Token
}
