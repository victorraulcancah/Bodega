package ventas

import (
	"go.laravel.com/date"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/comprobantes"
	"app/inventario"
	"app/respuesta"
	"app/ventas"
)

type SueltoForm struct {
	Modo      string   `json:"modo"`
	Valor     *float64 `json:"valor"`
	Redondear *bool    `json:"redondear"`
}

func (f *SueltoForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Modo, rule.Required, rule.In("medida", "chica", "monto")),
		rule.Field(&f.Valor, rule.Required, respuesta.Positivo("cantidad"), rule.Max(999999.0)).Label("cantidad"),
	)
}

type RebajaForm struct {
	Tipo  string   `json:"tipo"`
	Valor *float64 `json:"valor"`
}

func (f *RebajaForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Tipo, rule.Required, rule.In("monto", "porcentaje")),
		rule.Field(&f.Valor, rule.Required, respuesta.Positivo("descuento"), rule.Max(9999999.0)).Label("descuento"),
	)
}

func (f *RebajaForm) descuento() *inventario.Descuento {
	if f == nil {
		return nil
	}

	return &inventario.Descuento{Tipo: f.Tipo, Valor: *f.Valor}
}

// LineaForm es de un empaque (presentacion_id, cantidad, precio) o suelta
// (producto_id, suelto). Al corregir, linea_id señala una que ya estaba.
type LineaForm struct {
	LineaID        *int64      `json:"linea_id"`
	PresentacionID *int64      `json:"presentacion_id"`
	Cantidad       *float64    `json:"cantidad"`
	Precio         *float64    `json:"precio"`
	ProductoID     *int64      `json:"producto_id"`
	Suelto         *SueltoForm `json:"suelto"`
	Descuento      *RebajaForm `json:"descuento"`
	Regalo         *bool       `json:"regalo"`
}

func (f *LineaForm) Rules() validation.Rules {
	empaque := f.Suelto == nil
	nuevo := empaque && f.LineaID == nil

	return validation.For(f,
		rule.Field(&f.PresentacionID, rule.When(nuevo, rule.Required)),
		rule.Field(&f.Cantidad, rule.When(nuevo, rule.Required),
			rule.When(empaque, respuesta.Positivo("cantidad"), rule.Max(999999.0))).Label("cantidad"),
		rule.Field(&f.Precio, rule.When(empaque, respuesta.Positivo("precio"), rule.Max(999999.0))).Label("precio"),
		rule.Field(&f.ProductoID, rule.When(!empaque, rule.Required)),
	)
}

func lineas(formularios []LineaForm) []ventas.Linea {
	lista := make([]ventas.Linea, len(formularios))
	for i, f := range formularios {
		l := ventas.Linea{
			LineaID: f.LineaID, Descuento: f.Descuento.descuento(), Regalo: f.Regalo != nil && *f.Regalo,
		}
		if f.Suelto != nil {
			l.ProductoID = f.ProductoID
			l.Suelto = &ventas.Suelto{
				Modo: f.Suelto.Modo, Valor: *f.Suelto.Valor,
				Redondear: f.Suelto.Redondear == nil || *f.Suelto.Redondear,
			}
		} else {
			l.PresentacionID, l.Cantidad, l.Precio = f.PresentacionID, f.Cantidad, f.Precio
		}
		lista[i] = l
	}

	return lista
}

type CotizarForm struct {
	Lineas    []LineaForm `json:"lineas"`
	Descuento *RebajaForm `json:"descuento"`
}

func (f *CotizarForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Lineas, rule.Required, rule.Max(200)))
}

type ClienteDeComprobante struct {
	NumDoc    *string `json:"num_doc"`
	Nombre    *string `json:"nombre"`
	Direccion *string `json:"direccion"`
}

func (f *ClienteDeComprobante) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.NumDoc, rule.Max(15)).Label("número de documento"),
		rule.Field(&f.Nombre, rule.Max(150)).Label("nombre del cliente"),
		rule.Field(&f.Direccion, rule.Max(255)).Label("comprobante.cliente.direccion"),
	)
}

// ComprobanteForm es la boleta o factura que se pide para una venta.
type ComprobanteForm struct {
	Tipo    string                `json:"tipo"`
	Cliente *ClienteDeComprobante `json:"cliente"`
	// Cuándo paga lo fiado: SUNAT lo pide en las facturas.
	Vence *string `json:"vence"`
}

func (f *ComprobanteForm) Rules(r *web.Request) (validation.Rules, error) {
	return validation.For(f,
		rule.Field(&f.Tipo, rule.Required, rule.In("boleta", "factura")),
		rule.Field(&f.Vence, rule.DateFormat("2006-01-02"),
			rule.Message(rule.After(date.Today(r)), "La fecha de pago debe ser posterior a hoy.")),
	), nil
}

func (f *ComprobanteForm) pedido() *comprobantes.DeVenta {
	if f == nil {
		return nil
	}
	p := &comprobantes.DeVenta{Tipo: f.Tipo, Vence: texto(f.Vence)}
	if c := f.Cliente; c != nil {
		p.Cliente = comprobantes.Cliente{NumDoc: texto(c.NumDoc), Nombre: texto(c.Nombre), Direccion: texto(c.Direccion)}
	}

	return p
}

type EmitirForm struct {
	Comprobante *ComprobanteForm `json:"comprobante"`
}

func (f *EmitirForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Comprobante, rule.Required))
}

func texto(v *string) string {
	if v == nil {
		return ""
	}

	return *v
}

type PagoForm struct {
	MedioPagoID *int64   `json:"medio_pago_id"`
	Recibido    *float64 `json:"recibido"`
	Cliente     *string  `json:"cliente"`
	ClienteID   *int64   `json:"cliente_id"`
}

func (f *PagoForm) pago() ventas.Pago {
	p := ventas.Pago{Recibido: f.Recibido, ClienteID: f.ClienteID}
	if f.MedioPagoID != nil {
		p.MedioPagoID = *f.MedioPagoID
	}
	if f.Cliente != nil {
		p.Cliente = *f.Cliente
	}

	return p
}

type NuevaForm struct {
	Lineas            []LineaForm      `json:"lineas"`
	Descuento         *RebajaForm      `json:"descuento"`
	ReferenciaExterna *string          `json:"referencia_externa"`
	MedioPagoID       *int64           `json:"medio_pago_id"`
	Recibido          *float64         `json:"recibido"`
	Cliente           *string          `json:"cliente"`
	ClienteID         *int64           `json:"cliente_id"`
	Comprobante       *ComprobanteForm `json:"comprobante"`
}

func (f *NuevaForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Lineas, rule.Required, rule.Max(200)),
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
		rule.Field(&f.MedioPagoID, rule.Required).Label("medio de pago"),
		rule.Field(&f.Recibido, rule.Min(0.0), rule.Max(9999999.0)).Label("monto recibido"),
		rule.Field(&f.Cliente, rule.Max(150)).Label("cliente"),
	)
}

type CotizarCorreccionForm struct {
	Lineas []LineaForm `json:"lineas"`
}

func (f *CotizarCorreccionForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Lineas, rule.Required, rule.Max(200)))
}

type EditarForm struct {
	Lineas            []LineaForm `json:"lineas"`
	ReferenciaExterna *string     `json:"referencia_externa"`
	MedioPagoID       *int64      `json:"medio_pago_id"`
	Recibido          *float64    `json:"recibido"`
	Cliente           *string     `json:"cliente"`
	ClienteID         *int64      `json:"cliente_id"`
	MoverCaja         *bool       `json:"mover_caja"`
}

func (f *EditarForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Lineas, rule.Required, rule.Max(200)),
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
		rule.Field(&f.MedioPagoID, rule.Required).Label("medio de pago"),
		rule.Field(&f.Recibido, rule.Min(0.0), rule.Max(9999999.0)).Label("monto recibido"),
		rule.Field(&f.Cliente, rule.Max(150)).Label("cliente"),
	)
}

type AnularForm struct {
	Motivo string `json:"motivo"`
}

func (f *AnularForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Motivo, rule.Required, rule.Max(150)).Label("motivo"))
}
