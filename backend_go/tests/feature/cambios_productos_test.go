package feature_test

import (
	"slices"
	"testing"
	"time"

	"go.laravel.com/date"
	"go.laravel.com/db"
)

type catalogo struct {
	Data []struct {
		ID int64 `json:"id"`
	} `json:"data"`
	Ahora   string `json:"ahora"`
	Activos int    `json:"activos"`
}

// Deja todo como si fuera de hace una hora, para ver solo lo que cambie después.
func envejecer(s *tienda) {
	s.t.Helper()
	antes := date.Now(s.c.Context()).Add(-time.Hour).Format("2006-01-02 15:04:05")
	for _, tabla := range []string{"productos", "presentaciones", "clasificaciones"} {
		if _, err := db.Table(tabla).WhereNotNull("id").Update(s.c.Context(), db.Values{"updated_at": antes}); err != nil {
			s.t.Fatal(err)
		}
	}
}

func TestElTelefonoPuedePedirSoloLosProductosQueCambiaron(t *testing.T) {
	s := abrirTienda(t)
	s.abrirCaja(100)
	envejecer(s)
	pedir := func(desde string) catalogo {
		t.Helper()

		return s.dueno.GetJSON("/api/productos?desde=" + desde).AssertOK().JSON[catalogo]()
	}
	hace := date.Now(s.c.Context()).Add(-10 * time.Minute).Format("2006-01-02+15:04:05")
	cambiaron := func() []int64 {
		ids := []int64{}
		for _, p := range pedir(hace).Data {
			ids = append(ids, p.ID)
		}
		slices.Sort(ids)

		return ids
	}
	todos := s.dueno.GetJSON("/api/productos").AssertOK().JSON[catalogo]()
	if todos.Ahora == "" || todos.Activos != len(todos.Data) {
		t.Fatalf("%+v", todos)
	}
	if ids := cambiaron(); len(ids) != 0 {
		t.Fatalf("nada cambió todavía: %v", ids)
	}

	// Vender cambia el stock.
	s.vender("Efectivo", nil, linea(s.galleta, "Unidad", 1)).AssertCreated()
	if ids := cambiaron(); !slices.Equal(ids, []int64{s.galleta.ID}) {
		t.Fatalf("tras vender: %v", ids)
	}

	// Cambiar un precio toca la presentación.
	envejecer(s)
	s.dueno.PutJSON(ruta("/api/presentaciones/%d/precio", s.galleta.id("Unidad")), json{"precio_venta": 9}).AssertOK()
	if ids := cambiaron(); !slices.Equal(ids, []int64{s.galleta.ID}) {
		t.Fatalf("tras cambiar el precio: %v", ids)
	}

	// Renombrar la categoría cambia lo que se ve en sus productos.
	envejecer(s)
	s.dueno.PutJSON(ruta("/api/clasificaciones/%d", s.categoria), json{"nombre": "Otro nombre"}).AssertOK()
	if ids := cambiaron(); len(ids) != todos.Activos {
		t.Fatalf("tras renombrar: %v", ids)
	}
}
