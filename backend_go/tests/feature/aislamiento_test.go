package feature_test

import (
	"testing"
)

// Lo de una bodega no existe para otra: ni se ve, ni se cambia, ni se usa.
func TestUnaBodegaNoTocaNadaDeOtra(t *testing.T) {
	s, _ := facturando(t)
	configurar(t, s.dueno)
	s.abrirCaja(100)
	cliente := s.dueno.PostJSON("/api/clientes", json{"nombre": "Ana"}).AssertCreated().JSON[conID]().Data.ID
	venta := leerVenta(s.vender("Efectivo", nil, linea(s.galleta, "Unidad", 2)).AssertCreated()).ID
	compra := leerCompra(s.dueno.PostJSON("/api/compras", json{"lineas": []json{
		{"presentacion_id": s.galleta.id("Caja x 48"), "cantidad": 1, "costo_unitario": 27},
	}}).AssertCreated()).ID
	emitido := leerEmitido(s.dueno.PostJSON("/api/comprobantes", boleta(nil)).AssertCreated()).ID
	efectivo := s.medio("Efectivo")
	otra := s.otraTienda()

	for _, direccion := range []string{
		ruta("/api/productos/%d", s.galleta.ID), ruta("/api/productos/%d/movimientos", s.galleta.ID),
		ruta("/api/ventas/%d", venta), ruta("/api/ventas/%d/pdf", venta), ruta("/api/compras/%d", compra),
		ruta("/api/comprobantes/%d", emitido), ruta("/api/comprobantes/%d/xml", emitido),
		ruta("/api/comprobantes/%d/pdf", emitido), ruta("/api/clientes/%d/estado-de-cuenta", cliente),
	} {
		otra.GetJSON(direccion).AssertNotFound()
	}
	otra.PutJSON(ruta("/api/presentaciones/%d/precio", s.galleta.id("Unidad")), json{"precio_venta": 1}).AssertNotFound()
	otra.PostJSON(ruta("/api/productos/%d/ajustes", s.galleta.ID), json{"stock": 0, "motivo": "x"}).AssertNotFound()
	otra.DeleteJSON(ruta("/api/productos/%d", s.galleta.ID), nil).AssertNotFound()
	otra.PutJSON(ruta("/api/clientes/%d", cliente), json{"nombre": "Otro"}).AssertNotFound()
	otra.PostJSON(ruta("/api/ventas/%d/anular", venta), json{"motivo": "x"}).AssertNotFound()
	otra.PostJSON(ruta("/api/compras/%d/anular", compra), json{"motivo": "x"}).AssertNotFound()

	// Tampoco puede vender lo ajeno ni cobrar con un medio ajeno.
	otra.PostJSON("/api/ventas", json{"medio_pago_id": efectivo, "recibido": 100,
		"lineas": []json{linea(s.galleta, "Unidad", 1)}}).AssertStatus(422)
	for _, direccion := range []string{"/api/productos", "/api/ventas", "/api/compras", "/api/clientes", "/api/comprobantes"} {
		otra.GetJSON(direccion).AssertOK().AssertJSONCount("data", 0)
	}
	s.stock(s.galleta, 286)
}
