package feature_test

import (
	"testing"

	"go.laravel.com/webtest"
)

func (s *tienda) mover(caja int64, tipo string, monto float64, motivo, referencia string) *webtest.Response {
	cuerpo := json{"caja_id": caja, "tipo": tipo, "monto": monto, "motivo": motivo}
	if referencia != "" {
		cuerpo["referencia_externa"] = referencia
	}

	return s.dueno.PostJSON("/api/caja/movimientos", cuerpo)
}

func TestLosMediosDePago(t *testing.T) {
	s := abrirTienda(t)
	s.dueno.GetJSON("/api/medios-pago").AssertOK().
		AssertJSONCount("data", 4).
		AssertJSONPath("data.0.nombre", "Efectivo").
		AssertJSONPath("data.3.tipo", "credito")

	s.dueno.PostJSON("/api/medios-pago", json{"nombre": "Tarjeta", "tipo": "digital", "detalle": "POS"}).AssertCreated()
	tarjeta := s.medio("Tarjeta")
	s.dueno.PostJSON("/api/medios-pago", json{"nombre": "Tarjeta", "tipo": "digital"}).AssertInvalid("nombre")
	s.dueno.PostJSON("/api/medios-pago", json{"nombre": "Raro", "tipo": "bitcoin"}).AssertInvalid("tipo")
	s.vender("Tarjeta", nil, linea(s.galleta, "Unidad", 1)).AssertCreated().
		AssertJSONPath("data.medio_pago.nombre", "Tarjeta").
		AssertJSONPath("data.recibido", nil)

	// Cambiar el nombre no cambia lo ya cobrado, y el tipo no se toca.
	url := ruta("/api/medios-pago/%d", tarjeta)
	s.dueno.PutJSON(url, json{"nombre": "Visa", "tipo": "efectivo"}).AssertOK().AssertJSONPath("data.tipo", "digital")
	s.dueno.GetJSON("/api/ventas").AssertJSONPath("data.0.medio_pago.nombre", "Tarjeta")
	s.dueno.DeleteJSON(url).AssertInvalid("medio")
	s.dueno.PutJSON(url, json{"activo": false}).AssertOK().AssertJSONPath("data.detalle", "POS")
	s.dueno.GetJSON("/api/medios-pago").AssertJSONCount("data", 4)
	s.dueno.GetJSON("/api/medios-pago?todos=1").AssertJSONCount("data", 5)
	s.dueno.PostJSON("/api/ventas", json{"medio_pago_id": tarjeta, "lineas": []json{linea(s.galleta, "Unidad", 1)}}).
		AssertInvalid("medio_pago_id")
	s.dueno.PutJSON(ruta("/api/medios-pago/%d", s.medio("Efectivo")), json{"activo": false}).AssertInvalid("activo")
}

func TestElTurnoDeCajaCuentaSoloElEfectivo(t *testing.T) {
	s := abrirTienda(t)
	una := linea(s.galleta, "Unidad", 10) // S/ 8

	s.dueno.GetJSON("/api/caja").AssertOK().AssertJSONPath("data", nil)
	// Con la caja cerrada se vende igual, pero no entra en ningún turno.
	s.vender("Efectivo", nil, una).AssertCreated()

	caja := s.abrirCaja(50)
	s.dueno.PostJSON("/api/caja/abrir", json{"monto_apertura": 1}).AssertInvalid("caja")
	s.vender("Efectivo", nil, una).AssertCreated()
	s.vender("Yape", nil, una).AssertCreated()
	s.vender("Fiado", json{"cliente": "Juan"}, una).AssertCreated()

	s.mover(caja, "ingreso", 15, "Sencillo", "").AssertOK()
	s.mover(caja, "egreso", 30, "Pago de luz", "").AssertOK().AssertJSONPath("data.esperado", 43)
	s.mover(caja, "egreso", 43.5, "Demasiado", "").AssertInvalid("monto")

	s.dueno.GetJSON("/api/caja").
		AssertJSONPath("data.monto_apertura", 50).
		AssertJSONPath("data.ingresos", 15).
		AssertJSONPath("data.egresos", 30).
		AssertJSONPath("data.esperado", 43).
		AssertJSONCount("data.cobros", 3).
		AssertJSONCount("data.movimientos", 2).
		AssertJSONPath("data.movimientos.0.motivo", "Pago de luz").
		AssertJSONPath("data.movimientos.0.usuario", s.usuario.Name)

	s.dueno.PostJSON("/api/caja/cerrar", json{"caja_id": caja, "monto_contado": 41.5, "observacion": "Vuelto mal dado"}).
		AssertOK().
		AssertJSONPath("data.abierta", false).
		AssertJSONPath("data.esperado", 43).
		AssertJSONPath("data.diferencia", -1.5)
	s.dueno.PostJSON("/api/caja/cerrar", json{"caja_id": caja, "monto_contado": 0}).AssertInvalid("caja")
	s.mover(caja, "ingreso", 1, "Tarde", "").AssertInvalid("caja")

	s.dueno.GetJSON("/api/cajas").AssertJSONCount("data", 1).AssertJSONPath("data.0.diferencia", -1.5)
	s.dueno.GetJSON(ruta("/api/cajas/%d", caja)).AssertJSONPath("data.observacion", "Vuelto mal dado")

	// Se puede abrir otro turno.
	s.abrirCaja(41.5)
}

func TestUnReintentoNoAnotaDosVecesEnCaja(t *testing.T) {
	s := abrirTienda(t)
	caja := s.abrirCaja(0)
	s.mover(caja, "ingreso", 10, "Cambio", "cel-9").AssertOK()
	s.mover(caja, "ingreso", 10, "Cambio", "cel-9").AssertOK().AssertJSONPath("data.esperado", 10)
}

func TestCadaBodegaTieneSuCaja(t *testing.T) {
	s := abrirTienda(t)
	caja := s.abrirCaja(20)
	medio := s.medio("Yape")
	vecino := s.otraTienda()

	vecino.GetJSON("/api/caja").AssertJSONPath("data", nil)
	vecino.GetJSON(ruta("/api/cajas/%d", caja)).AssertNotFound()
	vecino.PutJSON(ruta("/api/medios-pago/%d", medio), json{"activo": false}).AssertNotFound()
	vecino.PostJSON("/api/caja/movimientos", json{"caja_id": caja, "tipo": "ingreso", "monto": 1, "motivo": "Ajeno"}).
		AssertInvalid("caja")
	vecino.PostJSON("/api/caja/abrir", json{"monto_apertura": 5}).AssertCreated()
}

func TestAnularUnaVentaDevuelveStockYDinero(t *testing.T) {
	s := abrirTienda(t)
	caja := s.abrirCaja(100)
	venta := leerVenta(s.vender("Efectivo", nil, linea(s.galleta, "Caja x 48", 1)).AssertCreated())
	url := ruta("/api/ventas/%d/anular", venta.ID)

	s.dueno.PostJSON(url, json{}).AssertInvalid("motivo")
	s.dueno.PostJSON(url, json{"motivo": "se arrepintió"}).AssertOK().
		AssertJSONPath("data.anulada.motivo", "se arrepintió").
		AssertJSONPath("data.anulada.por", s.usuario.Name)
	// Anular dos veces no devuelve dos veces.
	s.dueno.PostJSON(url, json{"motivo": "otra"}).AssertOK()
	s.stock(s.galleta, 240)
	s.dueno.GetJSON("/api/caja").AssertJSONPath("data.esperado", 100)
	s.dueno.GetJSON("/api/ventas").AssertJSONCount("data", 1).AssertJSONPath("resumen.total", 0)

	// La de un turno cerrado sale de la caja de ahora.
	vieja := leerVenta(s.vender("Efectivo", nil, linea(s.galleta, "Caja x 48", 1)).AssertCreated())
	s.dueno.PostJSON("/api/caja/cerrar", json{"caja_id": caja, "monto_contado": 134}).AssertOK()
	anular := ruta("/api/ventas/%d/anular", vieja.ID)
	s.dueno.PostJSON(anular, json{"motivo": "x"}).AssertInvalid("caja")
	s.abrirCaja(100)
	s.dueno.PostJSON(anular, json{"motivo": "x"}).AssertOK()
	s.dueno.GetJSON("/api/caja").
		AssertJSONPath("data.esperado", 66).
		AssertJSONPath("data.movimientos.0.automatico", true)
}

func TestCorregirUnaVenta(t *testing.T) {
	s := abrirTienda(t)
	s.abastecer(s.arroz, 100, 3.3)
	s.abastecer(s.galleta, 96, 0.5)
	s.abrirCaja(100)
	venta := leerVenta(s.vender("Efectivo", nil, linea(s.galleta, "Caja x 48", 1), linea(s.galleta, "Unidad", 10)).
		AssertCreated())
	url := ruta("/api/ventas/%d", venta.ID)
	cambio := json{
		"lineas": []json{
			{"linea_id": venta.Lineas[0].ID},
			{"linea_id": venta.Lineas[1].ID, "cantidad": 5},
			linea(s.arroz, "Kilo", 2),
		},
		"medio_pago_id": s.medio("Efectivo"), "recibido": 50, "referencia_externa": "e-1",
	}

	// La vista previa cuenta con lo que vuelve y no guarda nada.
	s.dueno.PostJSON(url+"/cotizar", cambio).AssertOK().
		AssertJSONPath("data.total", 46.4).
		AssertJSONPath("data.del_turno", true).
		AssertJSONPath("data.lineas.1.stock_resultante", 43)
	s.stock(s.galleta, 38)

	s.dueno.PutJSON(url, cambio).AssertOK().
		AssertJSONPath("data.total", 46.4).
		AssertJSONPath("data.vuelto", 3.6).
		AssertJSONPath("data.ganancia", 13.3).
		AssertJSONCount("data.lineas", 3).
		AssertJSONPath("data.cambios.0.total_anterior", 42).
		AssertJSONPath("data.cambios.0.por", s.usuario.Name)
	// Un reintento no corrige dos veces.
	s.dueno.PutJSON(url, cambio).AssertOK().AssertJSONCount("data.cambios", 1)
	s.stock(s.galleta, 43)
	s.stock(s.arroz, 98)
	s.dueno.GetJSON(ruta("/api/productos/%d", s.galleta.ID)).AssertJSONPath("data.costo_promedio", 0.5)
	s.dueno.GetJSON("/api/caja").AssertJSONPath("data.esperado", 146.4)
	s.dueno.GetJSON(ruta("/api/movimientos?producto_id=%d&tipo=correccion_venta", s.galleta.ID)).
		AssertJSONCount("data", 1).AssertJSONPath("data.0.stock_resultante", 48)

	// Anularla después devuelve solo lo que quedó.
	s.dueno.PostJSON(url+"/anular", json{"motivo": "x"}).AssertOK()
	s.stock(s.galleta, 96)
	s.stock(s.arroz, 100)
	s.dueno.GetJSON("/api/caja").AssertJSONPath("data.esperado", 100)
	s.dueno.PutJSON(url, cambio).AssertOK() // el reintento ya aplicado no falla
}

func TestLoFiadoRespetaLaLineaDeCredito(t *testing.T) {
	s := abrirTienda(t)
	caja := linea(s.galleta, "Caja x 48", 1)
	venta := leerVenta(s.vender("Fiado", json{"cliente": "Rosa"}, caja).AssertCreated())
	s.limite(*venta.ClienteID, 50)

	s.vender("Fiado", json{"cliente_id": *venta.ClienteID}, caja).AssertInvalid("cliente")
	s.stock(s.galleta, 192)
	s.vender("Fiado", json{"cliente_id": *venta.ClienteID}, linea(s.galleta, "Unidad", 10)).AssertCreated()
	s.vender("Fiado", json{"cliente_id": 999999}, caja).AssertInvalid("cliente_id")
}
