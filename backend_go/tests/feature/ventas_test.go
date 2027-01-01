package feature_test

import (
	"testing"
)

func TestCobrarDescuentaElStockYDaVueltoYGanancia(t *testing.T) {
	s := abrirTienda(t)

	s.vender("Efectivo", json{"recibido": 50}, linea(s.galleta, "Caja x 48", 1), suelto(s.arroz, "medida", 0.25)).
		AssertCreated().
		AssertJSONPath("data.numero_completo", "NV-000001").
		AssertJSONPath("data.total", 35.2).
		AssertJSONPath("data.vuelto", 14.8).
		// 34 − 27 de la caja y 1.2 − 0.825 del cuarto.
		AssertJSONPath("data.ganancia", 7.38).
		AssertJSONPath("data.lineas.1.suelto", true).
		AssertJSONPath("data.lineas.1.unidad_base", "kilogramo").
		AssertJSONPath("data.lineas.1.unidades_base", 0.25)
	s.stock(s.galleta, 192)
	s.stock(s.arroz, 149.75)

	s.vender("Yape", nil, linea(s.galleta, "Unidad", 2)).AssertCreated().AssertJSONPath("data.numero", 2)

	s.dueno.GetJSON("/api/ventas").AssertOK().
		AssertJSONCount("data", 2).
		AssertJSONPath("meta.total", 2).
		AssertJSONPath("resumen.cantidad", 2).
		AssertJSONPath("resumen.total", 36.8)
}

func TestCotizarCalculaLoSueltoSinGuardarNada(t *testing.T) {
	s := abrirTienda(t)

	s.cotizar(suelto(s.arroz, "medida", 0.25)).AssertOK().
		AssertJSONPath("data.total", 1.2).AssertJSONPath("data.lineas.0.regla", "precio de ¼ kg")
	s.cotizar(suelto(s.arroz, "chica", 300)).AssertOK().
		AssertJSONPath("data.total", 1.2).AssertJSONPath("data.lineas.0.regla", "redondeado a favor del cliente")
	s.cotizar(suelto(s.arroz, "monto", 2)).AssertOK().
		AssertJSONPath("data.lineas.0.unidades_base", 0.476).
		AssertJSONPath("data.lineas.0.stock_resultante", 149.524)
	s.stock(s.arroz, 150)
	s.dueno.GetJSON("/api/ventas").AssertJSONPath("resumen.cantidad", 0)

	// Lo suelto antes que un empaque: la app lee cada importe por su posición.
	s.cotizar(suelto(s.arroz, "medida", 0.25), linea(s.galleta, "Caja x 48", 1), suelto(s.arroz, "monto", 2)).
		AssertJSONPath("data.lineas.0.importe", 1.2).
		AssertJSONPath("data.lineas.1.importe", 34).
		AssertJSONPath("data.lineas.2.importe", 2)
	s.cotizar(suelto(s.arroz, "medida", 500), linea(s.galleta, "Unidad", 1)).AssertInvalid("lineas.0")
}

func TestSiUnaLineaNoAlcanzaNoSeVendeNinguna(t *testing.T) {
	s := abrirTienda(t)

	s.vender("Yape", nil,
		linea(s.galleta, "Caja x 48", 1),
		linea(s.arroz, "Saco 50 kg", 2),
		suelto(s.arroz, "medida", 60),
	).AssertInvalid("lineas.2")
	s.stock(s.galleta, 240)
	s.stock(s.arroz, 150)
	s.dueno.GetJSON("/api/movimientos").AssertJSONCount("data", 0)
	s.vender("Yape", nil, linea(s.galleta, "Caja x 48", 1.5)).AssertInvalid("lineas.0")
}

func TestElPagoSeRevisaAntesDeTocarElStock(t *testing.T) {
	s := abrirTienda(t)
	caja := linea(s.galleta, "Caja x 48", 1)

	s.vender("Efectivo", json{"recibido": 20}, caja).AssertInvalidMessage("recibido", "Faltan S/ 14.00.")
	s.vender("Fiado", nil, caja).AssertInvalid("cliente")
	s.stock(s.galleta, 240)

	s.vender("Fiado", json{"cliente": "Rosa"}, caja).AssertCreated().
		AssertJSONPath("data.cliente", "Rosa").
		AssertJSONPath("data.recibido", nil)
}

func TestUnReintentoNoCobraDosVeces(t *testing.T) {
	s := abrirTienda(t)
	datos := json{"referencia_externa": "cel-1"}

	primera := leerVenta(s.vender("Yape", datos, linea(s.galleta, "Caja x 48", 1)).AssertCreated())
	s.vender("Yape", datos, linea(s.galleta, "Caja x 48", 1)).AssertOK().AssertJSONPath("data.id", primera.ID)
	s.stock(s.galleta, 192)
}

func TestElCodigoDeBarrasLlevaAUnaSolaPresentacion(t *testing.T) {
	s := abrirTienda(t)
	caja := s.galleta.id("Caja x 48")

	s.dueno.GetJSON("/api/productos/codigo/7750000000045").AssertOK().
		AssertJSONPath("data.nombre", "Galleta Soda").
		AssertJSONPath("presentacion_id", caja)
	s.dueno.GetJSON("/api/productos/codigo/000").AssertNotFound()
	s.dueno.GetJSON("/api/productos?buscar=7750000000045").AssertJSONCount("data", 1)
	s.dueno.GetJSON("/api/productos?buscar=abarrotes").AssertJSONCount("data", 2)
	s.dueno.GetJSON("/api/productos?buscar=arroz").AssertJSONCount("data", 1)

	saco := s.arroz.id("Saco 50 kg")
	s.dueno.PutJSON(ruta("/api/presentaciones/%d/codigo", saco), json{"codigo_barras": "7750000000045"}).
		AssertInvalid("codigo_barras")
	s.dueno.PutJSON(ruta("/api/presentaciones/%d/codigo", saco), json{"codigo_barras": "999"}).AssertOK()
	s.dueno.GetJSON("/api/productos/codigo/999").AssertJSONPath("presentacion_id", saco)
}

func TestCrearUnProductoExigeLosDatosCompletos(t *testing.T) {
	s := abrirTienda(t)
	producto := func(nombre string, presentaciones ...json) json {
		return json{"nombre": nombre, "categoria_id": s.categoria, "unidad_base": "unidad", "presentaciones": presentaciones}
	}
	unidad := presentacion("Unidad", 1, 1, true, "")
	probar := func(cuerpo json, campo string) {
		t.Helper()
		s.dueno.PostJSON("/api/productos", cuerpo).AssertInvalid(campo)
	}

	probar(producto("Galleta Soda", unidad), "nombre")
	probar(producto("Sin base", presentacion("Caja", 6, 5, true, "")), "presentaciones")
	probar(producto("Sin compra", presentacion("Unidad", 1, 1, false, "")), "presentaciones")
	probar(producto("Media caja", unidad, presentacion("Raro", 1.5, 2, false, "")), "presentaciones.1.factor")
	probar(producto("Código usado", con(unidad, "codigo_barras", "7750000000038")), "presentaciones.0.codigo_barras")
	probar(producto("Repetido", con(unidad, "codigo_barras", "1"), presentacion("Caja", 6, 5, false, "1")),
		"presentaciones.1.codigo_barras")
	s.dueno.GetJSON("/api/productos").AssertJSONCount("data", 2)
}

func TestEditarAjustarYEliminarUnProducto(t *testing.T) {
	s := abrirTienda(t)
	url := ruta("/api/productos/%d", s.galleta.ID)
	edicion := json{
		"nombre": "Galleta Salada", "categoria_id": s.categoria, "unidad_base": "unidad",
		"presentaciones": []json{
			con(presentacion("Unidad", 1, 1, false, ""), "id", s.galleta.id("Unidad")),
			presentacion("Docena", 12, 10, true, "7750000000045"),
		},
	}

	s.dueno.PutJSON(url, edicion).AssertOK().
		AssertJSONPath("data.nombre", "Galleta Salada").
		AssertJSONCount("data.presentaciones", 2).
		AssertJSONPath("data.presentaciones.1.codigo_barras", "7750000000045")
	s.dueno.PutJSON(url, con(edicion, "unidad_base", "kilogramo")).AssertInvalid("unidad_base")

	s.dueno.DeleteJSON(url).AssertInvalid("producto")
	s.dueno.PostJSON(url+"/ajustes", json{"stock": 1.5, "motivo": "conteo"}).AssertInvalid("stock")
	s.dueno.PostJSON(url+"/ajustes", json{"stock": 240, "motivo": "conteo"}).AssertInvalid("stock")
	s.dueno.PostJSON(url+"/ajustes", json{"stock": 0, "motivo": "conteo"}).AssertOK().AssertJSONPath("data.stock", 0)
	s.dueno.GetJSON(url+"/movimientos").
		AssertJSONPath("data.0.tipo", "ajuste").
		AssertJSONPath("data.0.cantidad", -240).
		AssertJSONPath("data.0.importe", 135)
	s.dueno.DeleteJSON(url).AssertStatus(204)
	s.dueno.GetJSON("/api/productos").AssertJSONCount("data", 1)
	s.dueno.PutJSON(url, edicion).AssertInvalid("producto")

	s.dueno.GetJSON("/api/almacen/resumen").
		AssertJSONPath("data.productos", 1).AssertJSONPath("data.valor", 495)
}

func TestCadaBodegaVeYVendeSoloLoSuyo(t *testing.T) {
	s := abrirTienda(t)
	venta := leerVenta(s.vender("Yape", nil, linea(s.galleta, "Unidad", 1)).AssertCreated())
	vecino := s.otraTienda()

	vecino.GetJSON("/api/productos").AssertJSONCount("data", 0)
	vecino.GetJSON(ruta("/api/productos/%d", s.galleta.ID)).AssertNotFound()
	vecino.GetJSON("/api/productos/codigo/7750000000038").AssertNotFound()
	vecino.GetJSON(ruta("/api/ventas/%d", venta.ID)).AssertNotFound()
	vecino.GetJSON("/api/ventas").AssertJSONPath("resumen.cantidad", 0)
	vecino.PostJSON("/api/ventas/cotizar", json{"lineas": []json{linea(s.galleta, "Unidad", 1)}}).
		AssertInvalid("lineas.0.presentacion_id")
	vecino.PostJSON("/api/ventas/cotizar", json{"lineas": []json{suelto(s.arroz, "medida", 1)}}).
		AssertInvalid("lineas.0.producto_id")
	vecino.PostJSON(ruta("/api/ventas/%d/anular", venta.ID), json{"motivo": "x"}).AssertNotFound()
	s.stock(s.galleta, 239)
}

func TestElDescuentoYElRegalo(t *testing.T) {
	s := abrirTienda(t)
	s.abastecer(s.galleta, 96, 0.5)
	lineas := []json{
		con(linea(s.galleta, "Caja x 48", 1), "descuento", json{"tipo": "porcentaje", "valor": 10}),
		con(linea(s.galleta, "Unidad", 10), "descuento", json{"tipo": "monto", "valor": 2}),
	}
	s.cotizar(lineas...).AssertOK().
		AssertJSONPath("data.total", 36.6).
		AssertJSONPath("data.subtotal", 42).
		AssertJSONPath("data.descuento", 5.4).
		AssertJSONPath("data.lineas.0.importe", 30.6)

	dos := []json{linea(s.galleta, "Caja x 48", 1), linea(s.galleta, "Unidad", 10)}
	repartir := func(tipo string, valor float64) json {
		return json{"lineas": dos, "descuento": json{"tipo": tipo, "valor": valor}}
	}
	s.dueno.PostJSON("/api/ventas/cotizar", repartir("monto", 5)).AssertJSONPath("data.total", 37)
	s.dueno.PostJSON("/api/ventas/cotizar", repartir("monto", 42)).AssertInvalid("descuento")
	s.dueno.PostJSON("/api/ventas/cotizar", repartir("porcentaje", 100)).AssertInvalid("descuento")

	regalo := con(linea(s.galleta, "Unidad", 2), "regalo", true)
	s.vender("Efectivo", nil, regalo).AssertInvalid("lineas")
	s.vender("Efectivo", nil, linea(s.galleta, "Caja x 48", 1), regalo).AssertCreated().
		AssertJSONPath("data.total", 34).
		AssertJSONPath("data.regalos", 1.6).
		AssertJSONPath("data.descuento", 0).
		AssertJSONPath("data.ganancia", 9)
	s.stock(s.galleta, 46)

	s.abastecer(s.galleta, 96, 0.5)
	vendedor := s.empleado("Mostrador", "ventas.crear")
	vendedor.PostJSON("/api/ventas/cotizar", json{"lineas": []json{regalo}}).AssertInvalid("lineas.0")
	vendedor.PostJSON("/api/ventas/cotizar", repartir("monto", 1)).AssertInvalid("descuento")
}

func TestElVendedorVendePeroNoCambiaElCatalogo(t *testing.T) {
	s := abrirTienda(t)
	vendedor := s.empleado("Mostrador", "ventas.crear")

	vendedor.GetJSON("/api/productos").AssertOK().
		AssertJSONCount("data", 2).AssertJSONPath("data.0.costo_promedio", nil)
	vendedor.PostJSON("/api/clasificaciones", json{"tipo": "marca", "nombre": "Gloria"}).AssertForbidden()
	vendedor.PostJSON("/api/productos", json{}).AssertForbidden()
	vendedor.GetJSON("/api/movimientos").AssertForbidden()
	vendedor.PostJSON("/api/ventas", json{
		"medio_pago_id": s.medio("Plin"), "lineas": []json{linea(s.galleta, "Unidad", 1)},
	}).AssertCreated().AssertJSONPath("data.ganancia", nil)
	vendedor.PostJSON("/api/ventas/cotizar", json{"lineas": []json{con(linea(s.galleta, "Unidad", 1), "precio", 0.5)}}).
		AssertInvalid("lineas.0")
}

func TestLasMarcasTienenSubmarcasYNoSeDuplican(t *testing.T) {
	s := abrirTienda(t)
	marca := s.dueno.PostJSON("/api/clasificaciones", json{"tipo": "marca", "nombre": "Costeño"}).
		AssertCreated().JSON[conID]().Data.ID
	s.dueno.PostJSON("/api/clasificaciones", json{"tipo": "marca", "nombre": "Costeño"}).
		AssertOK().AssertJSONPath("data.id", marca)
	s.dueno.PostJSON("/api/clasificaciones", json{"tipo": "marca", "nombre": "Extra", "padre_id": marca}).AssertCreated()
	// Una categoría no puede colgar de una marca.
	s.dueno.PostJSON("/api/clasificaciones", json{"tipo": "categoria", "nombre": "X", "padre_id": marca}).
		AssertInvalid("padre_id")
	s.dueno.GetJSON("/api/clasificaciones?tipo=marca").
		AssertJSONCount("data", 1).AssertJSONPath("data.0.hijas.0.nombre", "Extra")

	s.dueno.DeleteJSON(ruta("/api/clasificaciones/%d", s.categoria)).AssertInvalid("clasificacion")
	s.dueno.DeleteJSON(ruta("/api/clasificaciones/%d", marca)).AssertStatus(204)
}
