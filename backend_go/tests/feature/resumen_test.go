package feature_test

import "testing"

type resumen struct {
	VentasHoy *float64 `json:"ventas_hoy"`
	Ganancia  *float64 `json:"ganancia_hoy"`
	PorCobrar *float64 `json:"por_cobrar"`
}

func leerResumen(t *testing.T, s *tienda) resumen {
	t.Helper()

	return s.dueno.GetJSON("/api/reportes/dashboard").AssertOK().JSON[data[resumen]]().Data
}

// El resumen queda guardado, pero cualquier cambio de la bodega lo renueva.
func TestElResumenGuardadoSeRenuevaConCadaCambio(t *testing.T) {
	s := abrirTienda(t)
	s.abrirCaja(100)
	s.vender("Efectivo", nil, linea(s.galleta, "Unidad", 2)).AssertCreated()
	antes := *leerResumen(t, s).VentasHoy
	// La segunda vez sale de lo guardado y dice lo mismo.
	if otra := *leerResumen(t, s).VentasHoy; otra != antes {
		t.Fatalf("%v y luego %v", antes, otra)
	}

	s.vender("Efectivo", nil, linea(s.galleta, "Unidad", 1)).AssertCreated()

	if ahora := *leerResumen(t, s).VentasHoy; ahora <= antes {
		t.Fatalf("no se renovó: %v y %v", antes, ahora)
	}
}

// Lo guardado es de toda la bodega: cada quien sigue viendo solo lo suyo.
func TestElResumenGuardadoRespetaLosPermisos(t *testing.T) {
	s := abrirTienda(t)
	s.abrirCaja(100)
	s.vender("Efectivo", nil, linea(s.galleta, "Unidad", 2)).AssertCreated()
	if leerResumen(t, s).Ganancia == nil {
		t.Fatal("el dueño ve la ganancia")
	}

	cajero := s.empleado("Cajero", "dashboard.ver", "ventas.ver")
	visto := cajero.GetJSON("/api/reportes/dashboard").AssertOK().JSON[data[resumen]]().Data
	if visto.VentasHoy == nil || visto.Ganancia != nil || visto.PorCobrar != nil {
		t.Fatalf("%+v", visto)
	}
}

// El resumen lo suma la base de datos y tiene que dar lo mismo que la lista.
func TestLasDeudasDelResumenCoincidenConLaLista(t *testing.T) {
	s := abrirTienda(t)
	s.abrirCaja(100)
	for i, nombre := range []string{"Ana", "Beto"} {
		cliente := s.dueno.PostJSON("/api/clientes", json{"nombre": nombre}).AssertCreated().JSON[conID]().Data.ID
		s.vender("Fiado", json{"cliente_id": cliente}, linea(s.galleta, "Unidad", float64(i+1))).AssertCreated()
		if nombre == "Beto" {
			s.dueno.PostJSON("/api/cuentas-por-cobrar/cobros", json{
				"contacto_id": cliente, "monto": 0.5, "medio_pago_id": s.medio("Efectivo"),
			}).AssertOK()
		}
	}

	lista := s.dueno.GetJSON("/api/cuentas-por-cobrar").AssertOK().JSON[data[struct {
		Total float64 `json:"total"`
	}]]().Data.Total
	if resumido := *leerResumen(t, s).PorCobrar; lista == 0 || resumido != lista {
		t.Fatalf("resumen %v, lista %v", resumido, lista)
	}
}
