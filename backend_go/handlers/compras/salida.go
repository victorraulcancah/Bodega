package compras

import (
	"go.laravel.com/web"

	"app/compras"
	"app/handlers/productos"
	"app/inventario"
	"app/models"
	"app/respuesta"
)

type deuda struct {
	Monto  float64 `json:"monto"`
	Pagado float64 `json:"pagado"`
	Vence  *string `json:"vence"`
}

type dinero struct {
	Pagado        float64 `json:"pagado"`
	Debe          float64 `json:"debe"`
	PorDevolverte float64 `json:"por_devolverte"`
	Devuelto      float64 `json:"devuelto"`
}

type parte struct {
	Medio string  `json:"medio"`
	Monto float64 `json:"monto"`
}

type pago struct {
	Medio   string  `json:"medio"`
	DeCaja  bool    `json:"de_caja"`
	Detalle []parte `json:"detalle"`
}

type porLlegar struct {
	Indice       int     `json:"indice"`
	Producto     string  `json:"producto"`
	Presentacion string  `json:"presentacion"`
	Pedido       float64 `json:"pedido"`
	Cantidad     float64 `json:"cantidad"`
	Importe      float64 `json:"importe"`
}

type devolvible struct {
	LineaID      int64   `json:"linea_id"`
	Producto     string  `json:"producto"`
	Presentacion string  `json:"presentacion"`
	Cantidad     float64 `json:"cantidad"`
	Importe      float64 `json:"importe"`
}

type anulada struct {
	Fecha  string  `json:"fecha"`
	Motivo *string `json:"motivo"`
	Por    *string `json:"por"`
}

type salida struct {
	ID         int64                  `json:"id"`
	Fecha      string                 `json:"fecha"`
	Total      float64                `json:"total"`
	Estado     string                 `json:"estado"`
	Proveedor  *string                `json:"proveedor"`
	Deuda      *deuda                 `json:"deuda"`
	Dinero     dinero                 `json:"dinero"`
	Pago       *pago                  `json:"pago"`
	PorRecibir *[]porLlegar           `json:"por_recibir"`
	NoLlego    []models.NoLlego       `json:"no_llego"`
	Devolvible []devolvible           `json:"devolvible"`
	Anulada    *anulada               `json:"anulada"`
	Lineas     []productos.Movimiento `json:"lineas"`
}

func permisos(r *web.Request) (productos.Permisos, error) { return productos.PermisosDe(r) }

func estado(c *models.Compra) string {
	switch {
	case c.AnuladaEl != nil:
		return "anulada"
	case c.PorRecibir != nil:
		if c.Recepciones == nil || len(c.Recepciones.V) == 0 {
			return "por_recibir"
		}

		return "parcial"
	case c.NoLlego != nil && len(c.NoLlego.V) > 0:
		return "incompleta"
	}

	return "recibida"
}

// Pide las líneas, el proveedor, la deuda con sus abonos y quién anuló.
func presentar(c *models.Compra, puede productos.Permisos) salida {
	s := salida{
		ID: c.ID, Fecha: c.Fecha.Format(respuesta.FechaHora), Total: c.Total, Estado: estado(c),
		NoLlego: []models.NoLlego{}, Devolvible: []devolvible{}, Lineas: []productos.Movimiento{},
	}
	if c.Proveedor != nil {
		s.Proveedor = &c.Proveedor.Nombre
	}

	var devoluciones []models.Devolucion
	if c.Devoluciones != nil {
		devoluciones = c.Devoluciones.V
	}
	valor, deDeuda, porDevolver, devuelto := 0.0, 0.0, 0.0, 0.0
	for _, d := range devoluciones {
		valor += d.Valor
		deDeuda += d.DeDeuda
		if d.Reembolso == nil {
			porDevolver += d.PorCobrar
		} else {
			devuelto += d.PorCobrar
		}
	}

	// Lo que se pagó al comprar: lo que costaba entonces menos lo que se quedó
	// debiendo.
	alComprar, abonado, debe := c.Total+valor, 0.0, 0.0
	if d := c.Deuda; d != nil {
		abonado = inventario.Redondear(d.Pagado(), 2)
		alComprar -= d.Monto + deDeuda
		// Anulada sin anular la compra: ya no se debe nada.
		if d.AnuladaEl == nil {
			debe = inventario.Redondear(d.Monto-abonado, 2)
		}
		if d.AnuladaEl == nil || c.AnuladaEl != nil {
			s.Deuda = &deuda{Monto: d.Monto, Pagado: abonado}
			if d.Vence != nil {
				vence := d.Vence.String()
				s.Deuda.Vence = &vence
			}
		}
	}
	s.Dinero = dinero{
		Pagado: inventario.Redondear(alComprar+abonado, 2), Debe: debe,
		PorDevolverte: inventario.Redondear(porDevolver, 2), Devuelto: inventario.Redondear(devuelto, 2),
	}

	if c.MedioPagoNombre != nil {
		s.Pago = &pago{Medio: *c.MedioPagoNombre, DeCaja: c.CajaMovimientoID != nil, Detalle: []parte{}}
		if c.Pagos != nil {
			for _, p := range c.Pagos.V {
				s.Pago.Detalle = append(s.Pago.Detalle, parte{p.Nombre, p.Monto})
			}
		}
	}
	if c.PorRecibir != nil {
		faltan := []porLlegar{}
		for i, l := range c.PorRecibir.V {
			if l.Cantidad <= 0 {
				continue
			}
			pedido := l.Cantidad
			if l.Pedido != nil {
				pedido = *l.Pedido
			}
			faltan = append(faltan, porLlegar{i, l.Producto, l.Presentacion, pedido, l.Cantidad, l.CostoTotal})
		}
		s.PorRecibir = &faltan
	}
	if c.NoLlego != nil && c.NoLlego.V != nil {
		s.NoLlego = c.NoLlego.V
	}
	if c.AnuladaEl != nil {
		s.Anulada = &anulada{Fecha: c.AnuladaEl.Format(respuesta.FechaHora), Motivo: c.MotivoAnulacion}
		if c.Anulador != nil {
			s.Anulada.Por = &c.Anulador.Name
		}
	}

	for _, linea := range c.Lineas {
		s.Lineas = append(s.Lineas, productos.PresentarMovimiento(linea, puede))
		if c.AnuladaEl != nil {
			continue
		}
		queda := linea.Cantidad
		for _, d := range devoluciones {
			for _, devuelta := range d.Lineas {
				if devuelta.LineaID == linea.ID {
					queda -= devuelta.Cantidad
				}
			}
		}
		if queda = inventario.Redondear(queda, 3); queda > 0 {
			s.Devolvible = append(s.Devolvible, devolvible{
				linea.ID, linea.ProductoNombre, linea.PresentacionNombre, queda,
				inventario.Redondear(linea.Importe*queda/linea.Cantidad, 2),
			})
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
	Total  float64    `json:"total"`
	Lineas []cotizada `json:"lineas"`
}

func presentarCotizacion(c *compras.Cotizacion, ganancias, costos bool) cotizacion {
	s := cotizacion{Total: c.Total, Lineas: []cotizada{}}
	for _, r := range c.Lineas {
		fila := cotizada{
			ProductoID: r.Producto.ID, Producto: r.Producto.Nombre, Presentacion: r.Presentacion,
			Cantidad: r.Cantidad, UnidadesBase: r.UnidadesBase, Importe: r.Importe,
			StockResultante: r.StockResultante, Regla: r.Regla,
		}
		if ganancias {
			fila.Ganancia = r.Ganancia
		}
		if costos {
			costo := r.CostoPromedio
			fila.CostoPromedio = &costo
		}
		s.Lineas = append(s.Lineas, fila)
	}

	return s
}
