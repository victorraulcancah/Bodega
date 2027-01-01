package feature_test

import (
	"fmt"
	"testing"

	"go.laravel.com/db"
	"go.laravel.com/httpclienttest"
	"go.laravel.com/laraveltest"
	"go.laravel.com/model"

	"app/models"
	"app/plan"
	"app/tests"
)

func (s *tienda) conPlan(codigo string) {
	s.t.Helper()
	if _, err := db.Table("empresas").WhereEq("id", s.empresa.ID).Update(s.c.Context(), db.Values{"plan": codigo}); err != nil {
		s.t.Fatal(err)
	}
	s.empresa.Plan = codigo
}

// llenar agrega productos activos hasta tener ese número.
func (s *tienda) llenar(total int) {
	s.t.Helper()
	ya, err := db.Table("productos").WhereEq("empresa_id", s.empresa.ID).Count(s.c.Context())
	if err != nil {
		s.t.Fatal(err)
	}
	for i := ya; i < total; i++ {
		err := model.Create(s.c.Context(), &models.Producto{
			EmpresaID: s.empresa.ID, Nombre: fmt.Sprintf("Relleno %d", i), CategoriaID: &s.categoria,
			UnidadBase: models.Unidad, TipoIgv: "gravado", Activo: true,
		})
		if err != nil {
			s.t.Fatal(err)
		}
	}
}

func TestLosProductosTienenTopeYCadaBodegaCuentaLoSuyo(t *testing.T) {
	s := abrirTienda(t)
	s.conPlan("basico")
	s.llenar(500)
	nuevo := func(categoria int64) json {
		return json{"nombre": "Aceite", "categoria_id": categoria, "unidad_base": "unidad",
			"presentaciones": []json{presentacion("Unidad", 1, 10, true, "")}}
	}

	s.dueno.PostJSON("/api/productos", nuevo(s.categoria)).AssertForbidden().
		AssertJSONPath("codigo", "limite_plan").AssertSee("hasta 500 productos")

	otra := s.otraTienda()
	categoria := otra.PostJSON("/api/clasificaciones", json{"tipo": "categoria", "nombre": "Abarrotes"}).
		AssertCreated().JSON[conID]().Data.ID
	otra.PostJSON("/api/productos", nuevo(categoria)).AssertCreated()
}

func TestElPlanBasicoNoTraeComprasNiCredito(t *testing.T) {
	s := abrirTienda(t)
	s.conPlan("basico")
	cliente := s.dueno.PostJSON("/api/clientes", json{"nombre": "Ana"}).AssertCreated().JSON[conID]().Data.ID

	yo := s.dueno.GetJSON("/api/auth/me").AssertOK().JSON[data[struct {
		Funciones []string `json:"funciones"`
		Permisos  []string `json:"permisos"`
	}]]().Data
	if len(yo.Funciones) != 0 {
		t.Fatalf("funciones: %v", yo.Funciones)
	}
	tiene := map[string]bool{}
	for _, p := range yo.Permisos {
		tiene[p] = true
	}
	for permiso, debe := range map[string]bool{
		"ventas.crear": true, "cuentas-por-cobrar.cobrar": true,
		"compras.crear": false, "proveedores.crear": false, "cuentas-por-pagar.ver": false,
	} {
		if tiene[permiso] != debe {
			t.Fatalf("%s: %v, se esperaba %v", permiso, tiene[permiso], debe)
		}
	}

	s.dueno.GetJSON("/api/compras").AssertForbidden()
	s.dueno.GetJSON("/api/proveedores").AssertForbidden()
	s.dueno.GetJSON("/api/cuentas-por-pagar").AssertForbidden()
	s.dueno.GetJSON(ruta("/api/clientes/%d/estado-de-cuenta", cliente)).
		AssertForbidden().AssertJSONPath("codigo", "plan_sin_funcion")
	s.dueno.PostJSON(ruta("/api/clientes/%d/anticipos", cliente), json{"monto": 10}).AssertForbidden()
	// Los fiados sí.
	s.dueno.GetJSON("/api/cuentas-por-cobrar").AssertOK()

	for _, plan := range []string{"bodega", "minimarket"} {
		s.conPlan(plan)
		s.dueno.GetJSON("/api/auth/me").AssertJSONPath("data.funciones", []string{"compras", "credito"})
		s.dueno.GetJSON("/api/proveedores").AssertOK()
		s.dueno.GetJSON("/api/compras").AssertOK()
	}
}

func TestAlTopeDeComprobantesSoloSalenLasNotas(t *testing.T) {
	s, _ := facturando(t)
	subirDatos(t, s.dueno, certificadoDePrueba(t), map[string]string{"entorno": "produccion"}).AssertOK()
	primero := leerEmitido(s.dueno.PostJSON("/api/comprobantes", boleta(nil)).AssertCreated())
	s.conPlan("basico")
	modelo, err := model.Query[models.Comprobante]().Find(s.c.Context(), primero.ID)
	if err != nil {
		t.Fatal(err)
	}
	// Hasta completar los 100 del mes.
	for i := range 99 {
		copia := modelo
		copia.ID, copia.Numero, copia.NombreArchivo, copia.ReferenciaExterna = 0, int64(1000+i), nil, nil
		if err := model.Create(s.c.Context(), &copia); err != nil {
			t.Fatal(err)
		}
	}

	s.dueno.PostJSON("/api/comprobantes", boleta(nil)).AssertForbidden().
		AssertJSONPath("codigo", "limite_plan").AssertSee("nota de venta")
	s.dueno.PostJSON("/api/notas", nota("nota_credito", primero.ID, nil)).AssertCreated()
}

func TestSoloLasConsultasNuevasGastanDelPlan(t *testing.T) {
	s := abrirTienda(t, laraveltest.Env(map[string]string{"APISPERU_TOKEN": "clave-de-prueba"}))
	api := httpclienttest.New(s.c).Respond("*", httpclienttest.JSON(map[string]string{
		"nombres": "ANA", "apellidoPaterno": "PRUEBA", "apellidoMaterno": "DEMO",
	}))
	s.conPlan("basico")
	for range 29 {
		if err := plan.RegistrarConsulta(s.c.Context(), s.empresa.ID); err != nil {
			t.Fatal(err)
		}
	}

	s.dueno.GetJSON("/api/documentos/00000001").AssertOK()
	// Lo ya consultado sale de lo guardado y no gasta.
	s.dueno.GetJSON("/api/documentos/00000001").AssertOK()
	s.dueno.GetJSON("/api/documentos/00000002").AssertInvalid("numero").
		AssertSee("Llegaste al tope de 30 consultas")
	api.AssertSentCount(1)
}

func TestElPlanMuestraLoUsado(t *testing.T) {
	s := abrirTienda(t)
	s.conPlan("bodega")
	s.empleado("Cajero", "ventas.ver")

	s.dueno.GetJSON("/api/plan").AssertOK().
		AssertJSONPath("data.codigo", "bodega").AssertJSONPath("data.nombre", "Bodega").
		AssertJSONPath("data.limites.usuarios", 4).AssertJSONPath("data.uso.usuarios", 2).
		AssertJSONPath("data.uso.productos", 2)
}

func TestElProveedorEligeElPlanYElNoTieneUno(t *testing.T) {
	c := tests.New(t)
	panel := admin(t, c)

	panel.PostJSON("/api/admin/empresas", nuevaBodega(json{"plan": "oro"})).AssertInvalid("plan")
	id := panel.PostJSON("/api/admin/empresas", nuevaBodega(json{"plan": "basico"})).AssertCreated().
		AssertJSONPath("data.plan", "basico").AssertJSONPath("data.plan_nombre", "Básico").
		JSON[conID]().Data.ID
	url := ruta("/api/admin/empresas/%d", id)
	panel.PutJSON(url, json{"nombre": "Bodega Rosita", "plan": "bodega"}).AssertOK().AssertJSONPath("data.plan", "bodega")
	// Sin elegir, se queda el que tenía.
	panel.PutJSON(url, json{"nombre": "Bodega Rosita"}).AssertOK().AssertJSONPath("data.plan", "bodega")

	panel.GetJSON("/api/plan").AssertNotFound()
	panel.GetJSON("/api/auth/me").AssertOK().AssertJSONPath("data.funciones", []string{})
}
