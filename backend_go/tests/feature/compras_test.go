package feature_test

import (
	"testing"

	"go.laravel.com/laraveltest"
	"go.laravel.com/webtest"

	"app/models"
)

// almacen es una bodega con un producto sin stock, para comprarlo.
type almacen struct {
	*tienda
	p productoCreado
}

func abrirAlmacen(t *testing.T) almacen {
	s := abrirTienda(t)

	return almacen{s, s.producto("Galleta de vainilla", "unidad", presentacion("Unidad", 1, 1, true, ""))}
}

// De 60 unidades a S/ 0.50.
func (a almacen) comprar(extra json) *webtest.Response {
	cuerpo := json{"lineas": []json{{"presentacion_id": a.p.id("Unidad"), "cantidad": 60, "costo_unitario": 0.5}}}
	for clave, valor := range extra {
		cuerpo[clave] = valor
	}

	return a.dueno.PostJSON("/api/compras", cuerpo)
}

func (a almacen) tipo(tipo string) int64 {
	a.t.Helper()
	for _, m := range a.dueno.GetJSON("/api/medios-pago").AssertOK().JSON[data[[]models.MedioPago]]().Data {
		if m.Tipo == tipo {
			return m.ID
		}
	}
	a.t.Fatalf("no hay medio %q", tipo)

	return 0
}

func (a almacen) proveedor() int64 {
	return a.dueno.PostJSON("/api/proveedores", json{"nombre": "Distribuidora"}).AssertCreated().JSON[conID]().Data.ID
}

func (a almacen) enCaja(c *laraveltest.Client, monto float64) {
	c.GetJSON("/api/caja").AssertOK().AssertJSONPath("data.esperado", monto)
}

type compraCreada struct {
	ID         int64 `json:"id"`
	Devolvible []struct {
		LineaID int64 `json:"linea_id"`
	} `json:"devolvible"`
}

func leerCompra(r *webtest.Response) compraCreada { return r.JSON[data[compraCreada]]().Data }

func TestPagarEnEfectivoSacaDeLaCajaYAnularLoDevuelve(t *testing.T) {
	a := abrirAlmacen(t)
	a.abrirCaja(100)

	compra := leerCompra(a.comprar(json{"medio_pago_id": a.tipo("efectivo"), "de_caja": true}).AssertCreated().
		AssertJSONPath("data.pago.de_caja", true).AssertJSONPath("data.deuda", nil)).ID
	a.enCaja(a.dueno, 70)

	a.dueno.PostJSON(ruta("/api/compras/%d/anular", compra), json{"motivo": "Se equivocó"}).AssertOK().
		AssertJSONPath("data.estado", "anulada")
	a.enCaja(a.dueno, 100)
	a.stock(a.p, 0)
}

func TestPagarConOtroEfectivoNoTocaLaCaja(t *testing.T) {
	a := abrirAlmacen(t)
	a.abrirCaja(100)

	a.comprar(json{"medio_pago_id": a.tipo("efectivo"), "de_caja": false}).AssertCreated().
		AssertJSONPath("data.pago.de_caja", false)
	a.enCaja(a.dueno, 100)
}

func TestSinCajaOSinEfectivoNoSeRegistraLaCompra(t *testing.T) {
	a := abrirAlmacen(t)
	pago := json{"medio_pago_id": a.tipo("efectivo"), "de_caja": true}

	a.comprar(pago).AssertInvalid("de_caja")
	a.abrirCaja(10)
	a.comprar(pago).AssertInvalid("monto")
	a.comprar(json{"medio_pago_id": a.tipo("credito")}).AssertInvalid("medio_pago_id")

	a.dueno.GetJSON("/api/compras").AssertJSONCount("data", 0)
	a.stock(a.p, 0)
}

func TestLoQueEstaPorRecibirEntraAlRecibirlo(t *testing.T) {
	a := abrirAlmacen(t)

	compra := leerCompra(a.comprar(json{"por_recibir": true}).AssertCreated().
		AssertJSONPath("data.por_recibir.0.producto", "Galleta de vainilla").AssertJSONCount("data.lineas", 0)).ID
	a.stock(a.p, 0)
	a.dueno.GetJSON("/api/compras?por_recibir=1").AssertJSONCount("data", 1)

	a.dueno.PostJSON(ruta("/api/compras/%d/recibir", compra), json{}).AssertOK().
		AssertJSONPath("data.por_recibir", nil).AssertJSONCount("data.lineas", 1)
	a.stock(a.p, 60)
	// Repetirlo no lo mete dos veces.
	a.dueno.PostJSON(ruta("/api/compras/%d/recibir", compra), json{}).AssertOK()
	a.stock(a.p, 60)
	a.dueno.GetJSON("/api/compras?por_recibir=1").AssertJSONCount("data", 0)
}

func TestAnularLoQueNuncaLlegoNoTocaElStock(t *testing.T) {
	a := abrirAlmacen(t)
	compra := leerCompra(a.comprar(json{"por_recibir": true})).ID

	a.dueno.PostJSON(ruta("/api/compras/%d/anular", compra), json{"motivo": "No llegó"}).AssertOK()
	a.stock(a.p, 0)
	a.dueno.PostJSON(ruta("/api/compras/%d/recibir", compra), json{}).AssertInvalid("compra")
	a.dueno.GetJSON("/api/compras?por_recibir=1").AssertJSONCount("data", 0)
}

func TestElPagoMixtoSacaDeLaCajaSoloElEfectivo(t *testing.T) {
	a := abrirAlmacen(t)
	a.abrirCaja(100)

	compra := leerCompra(a.comprar(json{"de_caja": true, "pagos": []json{
		{"medio_pago_id": a.tipo("efectivo"), "monto": 12},
		{"medio_pago_id": a.tipo("digital"), "monto": 18},
	}}).AssertCreated().AssertJSONCount("data.pago.detalle", 2).
		AssertJSONPath("data.pago.detalle.0.monto", 12).AssertJSONPath("data.deuda", nil)).ID
	a.enCaja(a.dueno, 88)

	a.dueno.PostJSON(ruta("/api/compras/%d/anular", compra), json{"motivo": "Se equivocó"}).AssertOK()
	a.enCaja(a.dueno, 100)
}

func TestUnaParteEnEfectivoYElRestoAlCredito(t *testing.T) {
	a := abrirAlmacen(t)
	a.abrirCaja(100)

	a.comprar(json{"credito": true, "proveedor_id": a.proveedor(), "de_caja": true, "pagos": []json{
		{"medio_pago_id": a.tipo("efectivo"), "monto": 10},
	}}).AssertCreated().AssertJSONPath("data.deuda.monto", 20)

	a.enCaja(a.dueno, 90)
	a.dueno.GetJSON("/api/cuentas-por-pagar").AssertJSONPath("data.total", 20)
}

func TestLosMontosCuadranConLaCompra(t *testing.T) {
	a := abrirAlmacen(t)
	efectivo, proveedor := a.tipo("efectivo"), a.proveedor()

	for _, extra := range []json{
		{"pagos": []json{{"medio_pago_id": efectivo, "monto": 10}}},
		{"pagos": []json{{"medio_pago_id": efectivo, "monto": 50}}},
		{"credito": true, "proveedor_id": proveedor, "pagos": []json{{"medio_pago_id": efectivo, "monto": 30}}},
	} {
		a.comprar(extra).AssertInvalid("pagos")
	}
	a.comprar(json{"pagos": []json{
		{"medio_pago_id": efectivo, "monto": 10}, {"medio_pago_id": efectivo, "monto": 20},
	}}).AssertInvalid("pagos.0.medio_pago_id", "pagos.1.medio_pago_id")

	a.dueno.GetJSON("/api/compras").AssertJSONCount("data", 0)
	a.stock(a.p, 0)
}

func TestLlegaUnaParteYDespuesElResto(t *testing.T) {
	a := abrirAlmacen(t)
	url := ruta("/api/compras/%d/recibir", leerCompra(a.comprar(json{"por_recibir": true})).ID)
	parte := json{"referencia_externa": "r1", "lineas": []json{{"indice": 0, "cantidad": 40}}}

	a.dueno.PostJSON(url, parte).AssertOK().AssertJSONPath("data.estado", "parcial").
		AssertJSONPath("data.por_recibir.0.pedido", 60).AssertJSONPath("data.por_recibir.0.cantidad", 20)
	// El reintento de la app no lo mete otra vez.
	a.dueno.PostJSON(url, parte).AssertOK()
	a.stock(a.p, 40)

	a.dueno.PostJSON(url, json{"lineas": []json{{"indice": 0, "cantidad": 25}}}).AssertInvalid("lineas")
	a.dueno.PostJSON(url, json{}).AssertOK().AssertJSONPath("data.estado", "recibida").AssertJSONPath("data.total", 30)
	a.stock(a.p, 60)
}

func TestCerrarIncompletaUnaCompraAlCreditoBajaLaDeuda(t *testing.T) {
	a := abrirAlmacen(t)
	compra := leerCompra(a.comprar(json{"por_recibir": true, "credito": true, "proveedor_id": a.proveedor()})).ID
	a.dueno.PostJSON(ruta("/api/compras/%d/recibir", compra), json{"lineas": []json{{"indice": 0, "cantidad": 40}}}).AssertOK()

	a.dueno.PostJSON(ruta("/api/compras/%d/finalizar", compra), json{"motivo": "No trajo completo"}).AssertOK().
		AssertJSONPath("data.estado", "incompleta").AssertJSONPath("data.total", 20).
		AssertJSONPath("data.no_llego.0.cantidad", 20).
		AssertJSONPath("data.dinero.debe", 20).AssertJSONPath("data.dinero.por_devolverte", 0)

	a.dueno.GetJSON("/api/cuentas-por-pagar").AssertJSONPath("data.total", 20)
	a.stock(a.p, 40)
}

func TestSiYaEstabaPagadaElProveedorQuedaDebiendo(t *testing.T) {
	a := abrirAlmacen(t)
	a.abrirCaja(100)
	compra := leerCompra(a.comprar(json{"por_recibir": true, "de_caja": true, "medio_pago_id": a.tipo("efectivo")})).ID
	a.dueno.PostJSON(ruta("/api/compras/%d/recibir", compra), json{"lineas": []json{{"indice": 0, "cantidad": 40}}}).AssertOK()

	a.dueno.PostJSON(ruta("/api/compras/%d/finalizar", compra), json{"motivo": "No trajo completo"}).AssertOK().
		AssertJSONPath("data.dinero.pagado", 30).AssertJSONPath("data.dinero.por_devolverte", 10)
	a.enCaja(a.dueno, 70)

	url := ruta("/api/compras/%d/reembolso", compra)
	plata := json{"medio_pago_id": a.tipo("efectivo"), "a_caja": true}
	a.dueno.PostJSON(url, plata).AssertOK().
		AssertJSONPath("data.dinero.por_devolverte", 0).AssertJSONPath("data.dinero.devuelto", 10)
	a.dueno.PostJSON(url, plata).AssertOK()
	a.enCaja(a.dueno, 80)
}

func TestPagadaEnParteBajaLaDeudaYElRestoSeDevuelve(t *testing.T) {
	a := abrirAlmacen(t)
	compra := leerCompra(a.comprar(json{
		"por_recibir": true, "credito": true, "proveedor_id": a.proveedor(),
		"pagos": []json{{"medio_pago_id": a.tipo("digital"), "monto": 25}},
	})).ID

	// No llegó nada: se le debían 5 y se le habían pagado 25.
	a.dueno.PostJSON(ruta("/api/compras/%d/finalizar", compra), json{"motivo": "Nunca vino"}).AssertOK().
		AssertJSONPath("data.total", 0).AssertJSONPath("data.deuda", nil).
		AssertJSONPath("data.dinero.debe", 0).AssertJSONPath("data.dinero.por_devolverte", 25)
	a.dueno.GetJSON("/api/cuentas-por-pagar").AssertJSONPath("data.total", 0)
}

func TestDevolverParteSacaStockYDevuelveLaPlata(t *testing.T) {
	a := abrirAlmacen(t)
	a.abrirCaja(100)
	efectivo := a.tipo("efectivo")
	compra := leerCompra(a.comprar(json{"de_caja": true, "medio_pago_id": efectivo}))
	url := ruta("/api/compras/%d/devolver", compra.ID)
	devolucion := json{
		"referencia_externa": "d1", "motivo": "Vino vencido",
		"lineas":    []json{{"linea_id": compra.Devolvible[0].LineaID, "cantidad": 10}},
		"reembolso": json{"medio_pago_id": efectivo, "a_caja": true},
	}

	a.dueno.PostJSON(url, devolucion).AssertOK().AssertJSONPath("data.total", 25).
		AssertJSONPath("data.devolvible.0.cantidad", 50).AssertJSONPath("data.dinero.devuelto", 5)
	a.dueno.PostJSON(url, devolucion).AssertOK()
	a.stock(a.p, 50)
	a.enCaja(a.dueno, 75)

	a.dueno.PostJSON(ruta("/api/compras/%d/anular", compra.ID), json{"motivo": "Se equivocó"}).AssertInvalid("compra")
	a.dueno.PostJSON(url, json{
		"motivo": "Vino vencido", "lineas": []json{{"linea_id": compra.Devolvible[0].LineaID, "cantidad": 51}},
	}).AssertInvalid("lineas")
}

func TestLosContactosYLasDeudasAnotadasAMano(t *testing.T) {
	a := abrirAlmacen(t)
	proveedor := a.dueno.PostJSON("/api/proveedores", json{"nombre": " Distribuidora ", "documento": "20123456789", "telefono": ""}).
		AssertCreated().AssertJSONPath("data.nombre", "Distribuidora").AssertJSONPath("data.telefono", nil).
		JSON[conID]().Data.ID
	a.dueno.PostJSON("/api/proveedores", json{"nombre": "Otro", "documento": "20123456789"}).AssertInvalid("documento")
	a.dueno.PostJSON("/api/proveedores", json{"nombre": "Otro", "documento": "123"}).AssertInvalid("documento")
	a.dueno.GetJSON("/api/proveedores?buscar=DISTRI").AssertJSONCount("data", 1)
	a.dueno.GetJSON("/api/proveedores?buscar=2012").AssertJSONCount("data", 1)
	a.dueno.GetJSON("/api/clientes").AssertJSONCount("data", 0)
	// Lo que no se envía se queda.
	a.dueno.PutJSON(ruta("/api/proveedores/%d", proveedor), json{"nombre": "Distribuidora SAC"}).AssertOK().
		AssertJSONPath("data.documento", "20123456789")
	a.dueno.PutJSON(ruta("/api/clientes/%d", proveedor), json{"nombre": "x"}).AssertNotFound()
	a.otraTienda().DeleteJSON(ruta("/api/proveedores/%d", proveedor), json{}).AssertNotFound()

	deuda := json{"proveedor_id": proveedor, "concepto": "Saldo anterior", "monto": 80, "vence": "2020-01-15"}
	a.dueno.PostJSON("/api/cuentas-por-pagar/deudas", deuda).AssertCreated().
		AssertJSONPath("data.total", 80).AssertJSONPath("data.cuentas.0.documentos.0.manual", true).
		AssertJSONPath("data.cuentas.0.documentos.0.vence", "2020-01-15")
	a.dueno.GetJSON("/api/asistente?pregunta=deudas+vencidas").AssertOK().
		AssertJSONPath("data.texto", "Se te pasó la fecha de pago de **1** deuda:\n- Distribuidora SAC: S/ 80.00, venció el 15/01")

	a.abrirCaja(100)
	pago := json{"contacto_id": proveedor, "medio_pago_id": a.tipo("efectivo"), "de_caja": true, "monto": 90}
	a.dueno.PostJSON("/api/cuentas-por-pagar/pagos", pago).AssertInvalid("monto")
	pago["monto"] = 30
	resumen := a.dueno.PostJSON("/api/cuentas-por-pagar/pagos", pago).AssertOK().
		AssertJSONPath("data.total", 50).AssertJSONPath("data.cuentas.0.documentos.0.abonos.0.del_turno", true)
	type cuentas struct {
		Cuentas []struct {
			Documentos []struct {
				ID     int64 `json:"id"`
				Abonos []struct {
					ID int64 `json:"id"`
				} `json:"abonos"`
			} `json:"documentos"`
		} `json:"cuentas"`
	}
	documento := resumen.JSON[data[cuentas]]().Data.Cuentas[0].Documentos[0]
	a.enCaja(a.dueno, 70)
	a.dueno.DeleteJSON(ruta("/api/cuentas-por-pagar/deudas/%d", documento.ID), json{}).AssertInvalid("deuda")

	// Corregir el pago mueve la diferencia; anularlo devuelve el resto.
	a.dueno.PutJSON(ruta("/api/abonos/%d", documento.Abonos[0].ID),
		json{"monto": 50, "medio_pago_id": a.tipo("efectivo")}).AssertOK().AssertJSONPath("data.total", 30)
	a.enCaja(a.dueno, 50)
	a.dueno.GetJSON("/api/cuentas-por-pagar").AssertJSONPath("data.total", 30)
	corregido := a.dueno.GetJSON("/api/cuentas-por-pagar").JSON[data[cuentas]]().Data.Cuentas[0].Documentos[0].Abonos[0].ID
	a.dueno.PostJSON(ruta("/api/abonos/%d/anular", corregido), json{}).AssertOK().AssertJSONPath("data.total", 80)
	a.enCaja(a.dueno, 100)

	a.dueno.DeleteJSON(ruta("/api/cuentas-por-pagar/deudas/%d", documento.ID), json{}).AssertOK().
		AssertJSONPath("data.total", 0)
	// Con historial no se borra: se oculta y libera su documento.
	a.dueno.DeleteJSON(ruta("/api/proveedores/%d", proveedor), json{}).AssertStatus(204)
	a.dueno.GetJSON("/api/proveedores").AssertJSONCount("data", 0)
	a.dueno.PostJSON("/api/proveedores", json{"nombre": "Nueva", "documento": "20123456789"}).AssertCreated()
}
