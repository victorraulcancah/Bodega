package feature_test

import (
	"fmt"
	"testing"

	"app/models"
	"app/tests"
)

type conID struct {
	Data struct {
		ID int64 `json:"id"`
	} `json:"data"`
}

func TestElDuenoCreaUnRolYUnEmpleado(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	dueno := c.WithToken(token(t, c, usuario(t, c, &empresa, models.Dueno)))

	rol := dueno.PostJSON("/api/roles", map[string]any{"nombre": "Cajero", "permisos": []string{"ventas.crear", "caja.abrir"}}).
		AssertCreated().
		AssertJSONPath("data.permisos", []string{"ventas.ver", "ventas.crear", "caja.ver", "caja.abrir"}).
		JSON[conID]()
	dueno.PostJSON("/api/roles", map[string]any{"nombre": "Cajero", "permisos": []string{"ventas.ver"}}).
		AssertUnprocessable().AssertJSONPath("errors.nombre.0", "Ya existe un rol con ese nombre.")
	dueno.PostJSON("/api/roles", map[string]any{"nombre": "Nada", "permisos": []string{}}).
		AssertUnprocessable().AssertJSONPath("errors.permisos.0", "Marca al menos un permiso.")
	dueno.PostJSON("/api/roles", map[string]any{"nombre": "Raro", "permisos": []string{"todo.borrar"}}).
		AssertUnprocessable()

	dueno.PostJSON("/api/usuarios", map[string]any{
		"name": "Luis", "email": "Luis@Bodega.test", "password": "password", "rol_id": rol.Data.ID,
	}).AssertCreated().
		AssertJSONPath("data.email", "luis@bodega.test").
		AssertJSONPath("data.rol_nombre", "Cajero")

	dueno.GetJSON("/api/roles").AssertOK().AssertJSONPath("data.0.usuarios", 1)
	dueno.DeleteJSON(fmt.Sprintf("/api/roles/%d", rol.Data.ID)).AssertUnprocessable()

	// El empleado no reparte permisos.
	ingreso := entrar(c, "luis@bodega.test", "password").AssertOK().JSON[conToken]()
	c.WithToken(ingreso.Token).GetJSON("/api/roles").AssertForbidden().
		AssertJSONPath("message", "No tienes permiso para esta acción.")
}

func TestUnaBodegaNoVeNiTocaLoDeOtra(t *testing.T) {
	c := tests.New(t)
	propia, ajena := bodega(t, c, -10, 30), bodega(t, c, -10, 30)
	dueno := c.WithToken(token(t, c, usuario(t, c, &propia, models.Dueno)))
	vecino := c.WithToken(token(t, c, usuario(t, c, &ajena, models.Dueno)))
	empleadoAjeno := usuario(t, c, &ajena, models.Vendedor)

	rolAjeno := vecino.PostJSON("/api/roles", map[string]any{"nombre": "Cajero", "permisos": []string{"ventas.ver"}}).
		AssertCreated().JSON[conID]()

	dueno.GetJSON("/api/roles").AssertOK().AssertJSONCount("data", 0)
	dueno.GetJSON("/api/usuarios").AssertOK().AssertJSONCount("data", 1)

	ruta := fmt.Sprintf("/api/roles/%d", rolAjeno.Data.ID)
	dueno.PutJSON(ruta, map[string]any{"nombre": "Mío", "permisos": []string{"ventas.ver"}}).AssertNotFound()
	dueno.DeleteJSON(ruta).AssertNotFound()
	dueno.PutJSON(fmt.Sprintf("/api/usuarios/%d", empleadoAjeno.ID), map[string]any{"name": "Mío"}).AssertNotFound()
	dueno.PostJSON("/api/usuarios", map[string]any{
		"name": "Ana", "email": "ana@bodega.test", "password": "password", "rol_id": rolAjeno.Data.ID,
	}).AssertUnprocessable().AssertJSONPath("errors.rol_id.0", "Elige un rol de tu bodega.")
}

func TestElPlanLimitaLosUsuarios(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30, func(e *models.Empresa) { e.Plan = "basico" })
	dueno := c.WithToken(token(t, c, usuario(t, c, &empresa, models.Dueno)))
	empleado := usuario(t, c, &empresa, models.Vendedor)

	rol := dueno.PostJSON("/api/roles", map[string]any{"nombre": "Cajero", "permisos": []string{"ventas.ver"}}).
		AssertCreated().JSON[conID]()
	nuevo := map[string]any{"name": "Ana", "email": "ana@bodega.test", "password": "password", "rol_id": rol.Data.ID}
	dueno.PostJSON("/api/usuarios", nuevo).AssertForbidden().AssertJSONPath("codigo", "limite_plan")

	// Al desactivar a uno queda un lugar; cambiar solo el estado no pide más datos.
	dueno.PutJSON(fmt.Sprintf("/api/usuarios/%d", empleado.ID), map[string]any{"activo": false}).
		AssertOK().AssertJSONPath("data.activo", false)
	dueno.PostJSON("/api/usuarios", nuevo).AssertCreated()
}
