// Package ventas responde las ventas.
package ventas

import (
	"app/handlers/productos"
	"app/inventario"
	"app/models"
	"app/respuesta"
	"app/ventas"
)

// Relaciones que lleva una venta al responderse.
var detalle = []string{"lineas.producto", "abonos", "anulador", "cambios.usuario", "comprobantes"}

type medio struct {
	ID     *int64 `json:"id"`
	Nombre string `json:"nombre"`
	Tipo   string `json:"tipo"`
}

type anulada struct {
	Fecha  string  `json:"fecha"`
	Motivo *string `json:"motivo"`
	Por    *string `json:"por"`
}

type cambio struct {
	Fecha         string  `json:"fecha"`
	Por           *string `json:"por"`
	TotalAnterior float64 `json:"total_anterior"`
	MedioAnterior string  `json:"medio_anterior"`
}

type comprobante struct {
	ID             int64   `json:"id"`
	Tipo           string  `json:"tipo"`
	NumeroCompleto string  `json:"numero_completo"`
	Estado         string  `json:"estado"`
	Mensaje        *string `json:"mensaje"`
}

type conNota struct {
	comprobante
	NotaCredito *comprobante `json:"nota_credito"`
}

type salida struct {
	ID             int64                  `json:"id"`
	Numero         int64                  `json:"numero"`
	NumeroCompleto string                 `json:"numero_completo"`
	Fecha          string                 `json:"fecha"`
	MedioPago      medio                  `json:"medio_pago"`
	Recibido       *float64               `json:"recibido"`
	Vuelto         float64                `json:"vuelto"`
	Cliente        *string                `json:"cliente"`
	ClienteID      *int64                 `json:"cliente_id"`
	Pagado         float64                `json:"pagado"`
	Anulada        *anulada               `json:"anulada"`
	Cambios        []cambio               `json:"cambios"`
	Total          float64                `json:"total"`
	Descuento      float64                `json:"descuento"`
	Regalos        float64                `json:"regalos"`
	Subtotal       float64                `json:"subtotal"`
	Ganancia       *float64               `json:"ganancia"`
	Lineas         []productos.Movimiento `json:"lineas"`
	Comprobante    *conNota               `json:"comprobante"`
}

var claves = map[string]string{"01": "factura", "03": "boleta", "07": "nota_credito", "08": "nota_debito"}

func resumen(c models.Comprobante) comprobante {
	return comprobante{
		ID: c.ID, Tipo: claves[c.TipoDoc], NumeroCompleto: ventas.NumeroComprobante(c),
		Estado: c.Estado, Mensaje: c.SunatMensaje,
	}
}

// Las notas de crédito cuelgan del comprobante vigente, no de la venta.
func presentar(v *models.Venta, notas []models.Comprobante, puede productos.Permisos) salida {
	s := salida{
		ID: v.ID, Numero: v.Numero, NumeroCompleto: v.NumeroCompleto(), Fecha: v.Fecha.Format(respuesta.FechaHora),
		MedioPago: medio{v.MedioPagoID, v.MedioPagoNombre, v.MedioPagoTipo},
		Recibido:  v.Recibido, Vuelto: v.Vuelto, Cliente: v.Cliente, ClienteID: v.ClienteID,
		Pagado: inventario.Redondear(v.Pagado(), 2), Total: v.Total,
		Cambios: []cambio{}, Lineas: []productos.Movimiento{},
	}
	if v.AnuladaEl != nil {
		s.Anulada = &anulada{Fecha: v.AnuladaEl.Format(respuesta.FechaHora), Motivo: v.MotivoAnulacion}
		if v.Anulador != nil {
			s.Anulada.Por = &v.Anulador.Name
		}
	}
	for _, c := range v.Cambios {
		fila := cambio{
			Fecha: c.Fecha.Format(respuesta.FechaHora), TotalAnterior: c.Antes.V.Total,
			MedioAnterior: c.Antes.V.MedioPago,
		}
		if c.Usuario != nil {
			fila.Por = &c.Usuario.Name
		}
		s.Cambios = append(s.Cambios, fila)
	}
	for _, linea := range v.Lineas {
		if linea.Regalo {
			s.Regalos += linea.Descuento
		} else {
			s.Descuento += linea.Descuento
		}
		s.Lineas = append(s.Lineas, productos.PresentarMovimiento(linea, puede))
	}
	s.Descuento, s.Regalos = inventario.Redondear(s.Descuento, 2), inventario.Redondear(s.Regalos, 2)
	s.Subtotal = inventario.Redondear(v.Total+s.Descuento, 2)
	if puede.Ganancias {
		s.Ganancia = &v.Ganancia
	}
	if n := len(v.Comprobantes); n > 0 {
		s.Comprobante = &conNota{comprobante: resumen(v.Comprobantes[n-1])}
		if len(notas) > 0 {
			nota := resumen(notas[len(notas)-1])
			s.Comprobante.NotaCredito = &nota
		}
	}

	return s
}

type cotizada struct {
	ProductoID      int64    `json:"producto_id"`
	Producto        string   `json:"producto"`
	Presentacion    string   `json:"presentacion"`
	Cantidad        float64  `json:"cantidad"`
	UnidadesBase    float64  `json:"unidades_base"`
	Importe         float64  `json:"importe"`
	Ganancia        *float64 `json:"ganancia"`
	StockResultante float64  `json:"stock_resultante"`
	CostoPromedio   *float64 `json:"costo_promedio"`
	Suelto          bool     `json:"suelto"`
	Descuento       float64  `json:"descuento"`
	Regalo          bool     `json:"regalo"`
	Regla           *string  `json:"regla"`
}

type cotizacion struct {
	Total     float64    `json:"total"`
	Subtotal  float64    `json:"subtotal"`
	Descuento float64    `json:"descuento"`
	Regalos   float64    `json:"regalos"`
	Ganancia  *float64   `json:"ganancia"`
	Lineas    []cotizada `json:"lineas"`
	// Solo al corregir: si es de otro turno, la app pregunta si el dinero se
	// mueve ahora.
	DelTurno *bool `json:"del_turno,omitzero"`
}

func presentarCotizacion(c *ventas.Cotizacion, ganancias, costos bool) cotizacion {
	s := cotizacion{
		Total: c.Total, Subtotal: c.Subtotal, Descuento: c.Descuento, Regalos: c.Regalos, Lineas: []cotizada{},
	}
	if ganancias {
		s.Ganancia = &c.Ganancia
	}
	for _, r := range c.Lineas {
		fila := cotizada{
			ProductoID: r.Producto.ID, Producto: r.Producto.Nombre, Presentacion: r.Presentacion,
			Cantidad: r.Cantidad, UnidadesBase: r.UnidadesBase, Importe: r.Importe,
			StockResultante: r.StockResultante, Suelto: r.Suelto, Descuento: r.Descuento, Regalo: r.Regalo,
			Regla: r.Regla,
		}
		if ganancias {
			fila.Ganancia = r.Ganancia
		}
		if costos {
			fila.CostoPromedio = &r.CostoPromedio
		}
		s.Lineas = append(s.Lineas, fila)
	}

	return s
}
