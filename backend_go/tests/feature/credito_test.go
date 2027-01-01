package feature_test

import (
	"testing"
	"time"

	"go.laravel.com/webtest"
)

// fiador es una bodega con la caja abierta, un cliente y aceite a S/ 10.
type fiador struct {
	almacen
	cliente int64
}

func abrirFiador(t *testing.T) fiador {
	s := abrirTienda(t)
	p := s.producto("Aceite", "unidad", presentacion("Unidad", 1, 10, true, ""))
	s.abastecer(p, 100, 6)
	f := fiador{almacen: almacen{s, p}}
	f.cliente = s.dueno.PostJSON("/api/clientes", json{"nombre": "Ana Ríos"}).AssertCreated().JSON[conID]().Data.ID
	s.abrirCaja(100)

	return f
}

func (f fiador) estado() *webtest.Response {
	return f.dueno.GetJSON(ruta("/api/clientes/%d/estado-de-cuenta", f.cliente))
}

func (f fiador) linea(limite any) *webtest.Response {
	return f.dueno.PutJSON(ruta("/api/clientes/%d/linea-de-credito", f.cliente), json{"limite_credito": limite})
}

func (f fiador) dinero(accion string, monto float64, referencia ...string) *webtest.Response {
	cuerpo := json{"monto": monto, "medio_pago_id": f.tipo("efectivo")}
	if len(referencia) > 0 {
		cuerpo["referencia_externa"] = referencia[0]
	}

	return f.dueno.PostJSON(ruta("/api/clientes/%d/", f.cliente)+accion, cuerpo)
}

func (f fiador) fiar(unidades float64) *webtest.Response {
	return f.vender("Fiado", json{"cliente_id": f.cliente}, linea(f.p, "Unidad", unidades))
}

func TestElAnticipoEntraALaCajaYCubreLoFiado(t *testing.T) {
	f := abrirFiador(t)
	f.dinero("anticipos", 50).AssertOK().AssertJSONPath("data.a_favor", 50).AssertJSONPath("data.deuda", 0)
	f.enCaja(f.dueno, 150)
	f.dueno.GetJSON("/api/cuentas-por-cobrar").AssertJSONPath("data.a_favor.0.saldo", 50)

	f.c.Travel(time.Minute)
	f.fiar(3).AssertCreated().AssertJSONPath("data.pagado", 30)
	f.estado().AssertJSONPath("data.a_favor", 20).AssertJSONPath("data.deuda", 0)

	// Lo que no alcanza queda como deuda.
	f.fiar(3).AssertCreated()
	f.estado().AssertJSONPath("data.a_favor", 0).AssertJSONPath("data.deuda", 10).
		AssertJSONCount("data.movimientos", 3).
		AssertJSONPath("data.movimientos.0.saldo", -50).AssertJSONPath("data.movimientos.2.saldo", 10)
	// El fiado cubierto no vuelve a sumar a la caja.
	f.enCaja(f.dueno, 150)
}

func TestUnAnticipoPagaLaDeudaYAlAnularLaVentaVuelve(t *testing.T) {
	f := abrirFiador(t)
	venta := leerVenta(f.fiar(3).AssertCreated()).ID
	f.dinero("anticipos", 40).AssertOK().AssertJSONPath("data.deuda", 0).AssertJSONPath("data.a_favor", 10)

	f.dueno.PostJSON(ruta("/api/ventas/%d/anular", venta), json{"motivo": "Se equivocó"}).AssertOK()
	f.estado().AssertJSONPath("data.a_favor", 40).AssertJSONPath("data.deuda", 0)
}

func TestSoloSeDevuelveLoQueTieneAFavorYSinRepetir(t *testing.T) {
	f := abrirFiador(t)
	f.dinero("anticipos", 50, "abc").AssertOK()
	f.dinero("anticipos", 50, "abc").AssertOK().AssertJSONPath("data.a_favor", 50)

	f.dinero("devoluciones", 60).AssertInvalid("monto")
	f.dinero("devoluciones", 20).AssertOK().AssertJSONPath("data.a_favor", 30)
	f.enCaja(f.dueno, 130)
}

func TestLaLineaDeCreditoPoneTopeALoFiado(t *testing.T) {
	f := abrirFiador(t)
	f.linea(25).AssertOK().AssertJSONPath("data.disponible", 25)
	f.dueno.PutJSON(ruta("/api/clientes/%d/linea-de-credito", f.cliente), json{}).AssertInvalid("limite_credito")

	f.fiar(2).AssertCreated()
	f.fiar(1).AssertInvalid("cliente")
	f.estado().AssertJSONPath("data.deuda", 20).AssertJSONPath("data.disponible", 5)
	f.stock(f.p, 98)

	// Lo adelantado amplía lo que puede llevarse.
	f.dinero("anticipos", 30).AssertOK().AssertJSONPath("data.disponible", 35)
	f.fiar(3).AssertCreated()

	f.linea(nil).AssertOK().AssertJSONPath("data.disponible", nil)
	f.fiar(20).AssertCreated()

	f.empleado("Cajero", "ventas.crear").GetJSON(ruta("/api/clientes/%d/estado-de-cuenta", f.cliente)).AssertForbidden()
	f.otraTienda().GetJSON(ruta("/api/clientes/%d/estado-de-cuenta", f.cliente)).AssertNotFound()
}

func TestSeCobraLoFiadoYElAsistenteLoCuenta(t *testing.T) {
	f := abrirFiador(t)
	f.fiar(3).AssertCreated()
	f.fiar(2).AssertCreated()

	f.dueno.GetJSON("/api/asistente?pregunta=qui%C3%A9n+me+debe").AssertOK().
		AssertJSONPath("data.texto", "Te deben **S/ 50.00**:\n- Ana Ríos: S/ 50.00").
		AssertJSONPath("data.ir", "cuentas-por-cobrar")
	cobro := json{"contacto_id": f.cliente, "medio_pago_id": f.tipo("efectivo"), "monto": 35}
	f.dueno.PostJSON("/api/cuentas-por-cobrar/cobros", cobro).AssertOK().AssertJSONPath("data.total", 15)
	f.enCaja(f.dueno, 135)
	f.dueno.GetJSON("/api/cuentas-por-cobrar?estado=pagadas").AssertOK().
		AssertJSONPath("data.total", 30).AssertJSONCount("data.cuentas.0.documentos", 1)
}

func TestLosReportesYLaPantallaDeInicio(t *testing.T) {
	f := abrirFiador(t)
	// Dos ventas el mismo día: se suman en una sola fila.
	f.vender("Efectivo", nil, linea(f.p, "Unidad", 2)).AssertCreated()
	f.c.Travel(time.Minute)
	f.vender("Efectivo", nil, linea(f.p, "Unidad", 1)).AssertCreated()
	f.comprar(json{}).AssertCreated()

	f.dueno.GetJSON("/api/reportes/ganancias").AssertOK().
		AssertJSONPath("data.cantidad", 2).AssertJSONPath("data.total", 30).
		AssertJSONPath("data.ganancia", 12).AssertJSONPath("data.costo", 18).
		AssertJSONCount("data.por_dia", 1).AssertJSONPath("data.por_producto.0.producto", "Aceite")
	f.dueno.GetJSON("/api/reportes/ganancias?desde=2020-01-01&hasta=2020-01-31").AssertOK().
		AssertJSONPath("data.total", 0).AssertJSONCount("data.por_dia", 0)
	f.dueno.GetJSON("/api/reportes/dashboard").AssertOK().
		AssertJSONPath("data.ventas_hoy", 30).AssertJSONPath("data.compras_hoy", 30).
		AssertJSONPath("data.en_caja", 130).AssertJSONPath("data.por_cobrar", 0).
		AssertJSONCount("data.semana", 7).AssertJSONPath("data.semana.6.total", 30).
		AssertJSONPath("data.mas_vendidos.0.importe", 30)

	cajero := f.empleado("Cajero", "ventas.crear", "dashboard.ver")
	cajero.GetJSON("/api/reportes/dashboard").AssertOK().
		AssertJSONPath("data.ganancia_hoy", nil).AssertJSONPath("data.en_caja", nil)
	cajero.GetJSON("/api/reportes/ganancias").AssertForbidden()
	cajero.GetJSON("/api/asistente?pregunta=cuanto+gane+hoy").AssertOK().
		AssertJSONPath("data.texto", "Tu usuario no tiene permiso para ver eso. Pídeselo al dueño de la bodega.")
}
