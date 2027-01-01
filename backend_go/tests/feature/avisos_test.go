package feature_test

import (
	"fmt"
	"strings"
	"testing"

	"go.laravel.com/broadcasttest"
	"go.laravel.com/laraveltest"

	"app/events"
	"app/models"
	"app/tests"
)

// Con el servidor de tiempo real configurado. Nadie escucha en ese puerto.
func conReverb() laraveltest.Option {
	return laraveltest.Env(map[string]string{
		"BROADCAST_CONNECTION": "reverb",
		"REVERB_APP_ID":        "bodega",
		"REVERB_APP_KEY":       "clave-publica",
		"REVERB_APP_SECRET":    "secreto-de-pruebas",
		"REVERB_HOST":          "127.0.0.1",
		"REVERB_PORT":          "1",
		"REVERB_SCHEME":        "http",
	})
}

func modulos(avisos *broadcasttest.Fake) []string {
	var lista []string
	for _, b := range avisos.Named("datos.actualizados") {
		lista = append(lista, b.Payload()["modulo"].(string))
	}

	return lista
}

func TestLaAppSabeComoEscucharSoloSuCanal(t *testing.T) {
	s := abrirTienda(t, conReverb())

	s.dueno.GetJSON("/api/tiempo-real").AssertOK().
		AssertJSONPath("data.clave", "clave-publica").AssertJSONPath("data.puerto", 1).
		AssertJSONPath("data.seguro", false).
		AssertJSONPath("data.canal", fmt.Sprintf("private-empresa.%d", s.empresa.ID)).
		AssertJSONMissingPath("data.secret")
}

func TestSinTiempoRealNoHayDondeConectarse(t *testing.T) {
	s := abrirTienda(t)

	s.dueno.GetJSON("/api/tiempo-real").AssertOK().AssertJSONPath("data", nil)
}

func TestCadaBodegaSoloEscuchaSuCanal(t *testing.T) {
	s := abrirTienda(t, conReverb())
	propio := json{"channel_name": fmt.Sprintf("private-empresa.%d", s.empresa.ID), "socket_id": "1.1"}
	respuesta := s.dueno.PostJSON("/api/broadcasting/auth", propio).AssertOK()
	if !strings.Contains(respuesta.Body, `"auth":"clave-publica:`) {
		t.Fatalf("permiso sin firma: %s", respuesta.Body)
	}
	s.dueno.PostJSON("/api/broadcasting/auth", json{"channel_name": fmt.Sprintf("private-empresa.%d", s.empresa.ID+1), "socket_id": "1.1"}).
		AssertForbidden()
	s.otraTienda().PostJSON("/api/broadcasting/auth", propio).AssertForbidden()
	s.c.WithToken("").PostJSON("/api/broadcasting/auth", propio).AssertUnauthorized()
}

func TestSiElTiempoRealEstaApagadoSeVendeIgual(t *testing.T) {
	s := abrirTienda(t, conReverb())

	s.vender("Efectivo", nil, linea(s.galleta, "Unidad", 2)).AssertCreated()
	s.stock(s.galleta, 238)
}

func TestAvisaLoQueSeGuardaYNoLoQueSeConsulta(t *testing.T) {
	s := abrirTienda(t)
	avisos := broadcasttest.New(s.c)

	s.dueno.GetJSON("/api/clientes").AssertOK()
	s.dueno.PostJSON("/api/clientes", json{}).AssertInvalid("nombre")
	s.cotizar(linea(s.galleta, "Unidad", 1)).AssertOK()
	s.dueno.PutJSON("/api/auth/perfil", json{"name": "Otro nombre"}).AssertOK()
	if lista := modulos(avisos); len(lista) != 0 {
		t.Fatalf("no debía avisar: %v", lista)
	}

	s.dueno.PostJSON("/api/clientes", json{"nombre": "Rosa"}).AssertCreated()
	s.abrirCaja(50)
	s.dueno.PostJSON("/api/clasificaciones", json{"tipo": "marca", "nombre": "Gloria"}).AssertCreated()
	if lista := strings.Join(modulos(avisos), ","); lista != "clientes,caja,clasificaciones" {
		t.Fatalf("avisos: %s", lista)
	}
	avisos.AssertBroadcasted(func(e events.DatosActualizados, b broadcasttest.Broadcast) bool {
		return b.Channels[0].String() == fmt.Sprintf("private-empresa.%d", s.empresa.ID) && len(b.Payload()) == 1
	})
}

// El último aviso de stock: qué productos y cuánto quedó.
func ultimoStock(t *testing.T, avisos *broadcasttest.Fake) string {
	t.Helper()
	lista := avisos.Named("stock.actualizado")
	if len(lista) == 0 {
		t.Fatal("no avisó el stock")
	}
	var partes []string
	for _, p := range lista[len(lista)-1].Payload()["productos"].([]any) {
		producto := p.(map[string]any)
		partes = append(partes, fmt.Sprintf("%v=%v", producto["id"], producto["stock"]))
	}

	return strings.Join(partes, ",")
}

func TestAvisaElStockAlVenderAnularAjustarYEliminar(t *testing.T) {
	s := abrirTienda(t)
	s.abrirCaja(100)
	avisos := broadcasttest.New(s.c)
	esperar := func(producto productoCreado, stock float64) {
		t.Helper()
		if quedo, debia := ultimoStock(t, avisos), fmt.Sprintf("%d=%v", producto.ID, stock); quedo != debia {
			t.Fatalf("aviso de stock: %q, se esperaba %q", quedo, debia)
		}
	}

	venta := leerVenta(s.vender("Efectivo", json{"referencia_externa": "v1"}, linea(s.galleta, "Unidad", 2)).AssertCreated())
	esperar(s.galleta, 238)

	// Un reintento de la app no cambia nada: tampoco avisa.
	antes := len(avisos.Named("stock.actualizado"))
	s.vender("Efectivo", json{"referencia_externa": "v1"}, linea(s.galleta, "Unidad", 2)).AssertOK()
	if len(avisos.Named("stock.actualizado")) != antes {
		t.Fatal("el reintento volvió a avisar el stock")
	}

	s.dueno.PostJSON(ruta("/api/ventas/%d/anular", venta.ID), json{"motivo": "Se equivocó"}).AssertOK()
	esperar(s.galleta, 240)

	s.dueno.PostJSON(ruta("/api/productos/%d/ajustes", s.arroz.ID), json{"stock": 149, "motivo": "Conteo"}).AssertOK()
	esperar(s.arroz, 149)

	s.dueno.PutJSON(ruta("/api/presentaciones/%d/precio", s.arroz.id("Kilo")), json{"precio_venta": 4.5}).AssertOK()
	esperar(s.arroz, 149)

	nuevo := s.producto("Producto de paso", "unidad", presentacion("Unidad", 1, 1, true, ""))
	esperar(nuevo, 0)
	s.dueno.DeleteJSON(ruta("/api/productos/%d", nuevo.ID), nil).AssertNoContent()
	if quedo := ultimoStock(t, avisos); quedo != "" {
		t.Fatalf("al eliminar se pide todo de nuevo, llegó %q", quedo)
	}
}

func TestLoPorRecibirAvisaElStockAlLlegar(t *testing.T) {
	a := abrirAlmacen(t)
	avisos := broadcasttest.New(a.c)

	compra := leerCompra(a.comprar(json{"por_recibir": true}).AssertCreated()).ID
	if len(avisos.Named("stock.actualizado")) != 0 {
		t.Fatal("no entró nada y avisó el stock")
	}

	a.dueno.PostJSON(ruta("/api/compras/%d/recibir", compra), json{}).AssertOK()
	if quedo, debia := ultimoStock(t, avisos), fmt.Sprintf("%d=60", a.p.ID); quedo != debia {
		t.Fatalf("al recibir: %q", quedo)
	}
	a.dueno.PostJSON(ruta("/api/compras/%d/anular", compra), json{"motivo": "Se equivocó"}).AssertOK()
	if quedo, debia := ultimoStock(t, avisos), fmt.Sprintf("%d=0", a.p.ID); quedo != debia {
		t.Fatalf("al anular: %q", quedo)
	}
}

func TestAvisaCuandoSunatResponde(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	avisos := broadcasttest.New(s.c)

	creado := leerEmitido(s.dueno.PostJSON("/api/comprobantes", boleta(nil)).AssertCreated())

	avisos.AssertBroadcasted(func(e events.ComprobanteActualizado, b broadcasttest.Broadcast) bool {
		return e.ID == creado.ID && e.Tipo == "boleta" && e.Estado == "aceptado"
	})
}

func TestAvisaALaBodegaQueLaSuspendieronORenovaron(t *testing.T) {
	c := tests.New(t)
	empresa := bodega(t, c, -10, 30)
	admin := c.WithToken(token(t, c, usuario(t, c, nil, models.SuperAdmin)))
	avisos := broadcasttest.New(c)

	admin.PatchJSON(ruta("/api/admin/empresas/%d/estado", empresa.ID), json{"estado": "suspendida"}).AssertOK()
	avisos.AssertBroadcasted(func(e events.EmpresaActualizada, _ broadcasttest.Broadcast) bool {
		return e.ID == empresa.ID && e.Estado == "suspendida"
	})
	admin.PostJSON(ruta("/api/admin/empresas/%d/suscripciones", empresa.ID), json{"meses": 1, "monto": 50}).AssertCreated()
	avisos.AssertBroadcastedTimes[events.EmpresaActualizada](2)
	// Lo del administrador no es un cambio dentro de la bodega.
	if lista := modulos(avisos); len(lista) != 0 {
		t.Fatalf("no debía avisar datos: %v", lista)
	}
}
