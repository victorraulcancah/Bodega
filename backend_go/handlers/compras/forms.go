package compras

import (
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/compras"
	"app/respuesta"
)

func si(v *bool) bool { return v != nil && *v }

type LineaForm struct {
	PresentacionID *int64   `json:"presentacion_id"`
	Cantidad       *float64 `json:"cantidad"`
	CostoUnitario  *float64 `json:"costo_unitario"`
	CostoTotal     *float64 `json:"costo_total"`
}

func (f *LineaForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.PresentacionID, rule.Required),
		rule.Field(&f.Cantidad, rule.Required, respuesta.Positivo("cantidad"), rule.Max(999999.0)).Label("cantidad"),
		// Lo que costó cada uno, o lo pagado por toda la línea.
		rule.Field(&f.CostoUnitario, rule.When(f.CostoTotal == nil, rule.Required),
			respuesta.Positivo("costo unitario"), rule.Max(999999.0)).Label("costo unitario"),
		rule.Field(&f.CostoTotal, respuesta.Positivo("costo total"), rule.Max(9999999.0)).Label("costo total"),
	)
}

type PagoForm struct {
	MedioPagoID *int64   `json:"medio_pago_id"`
	Monto       *float64 `json:"monto"`
}

func (f *PagoForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.MedioPagoID, rule.Required).Label("medio de pago"),
		rule.Field(&f.Monto, rule.Required, respuesta.Positivo("monto"), rule.Max(9999999.0)),
	)
}

// Form sirve para registrar una compra y para cotizarla.
type Form struct {
	ReferenciaExterna *string     `json:"referencia_externa"`
	ProveedorID       *int64      `json:"proveedor_id"`
	Credito           *bool       `json:"credito"`
	Vence             *string     `json:"vence"`
	MedioPagoID       *int64      `json:"medio_pago_id"`
	DeCaja            *bool       `json:"de_caja"`
	Pagos             []PagoForm  `json:"pagos"`
	PorRecibir        *bool       `json:"por_recibir"`
	Lineas            []LineaForm `json:"lineas"`
}

func (f *Form) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
		rule.Field(&f.Vence, rule.DateFormat("2006-01-02")),
		rule.Field(&f.Pagos, rule.Max(10)),
		rule.Field(&f.Lineas, rule.Required, rule.Max(200)),
	)
}

func validar(r *web.Request) (Form, error) {
	form, err := r.Validate[Form]()
	if err != nil {
		return form, err
	}
	ids := make([]int64, len(form.Pagos))
	for i, p := range form.Pagos {
		ids[i] = *p.MedioPagoID
	}

	return form, respuesta.Distintos("pagos", "medio_pago_id", ids)
}

func (f *Form) lineas() []compras.Linea {
	lista := make([]compras.Linea, len(f.Lineas))
	for i, l := range f.Lineas {
		lista[i] = compras.Linea{
			PresentacionID: *l.PresentacionID, Cantidad: *l.Cantidad,
			CostoUnitario: l.CostoUnitario, CostoTotal: l.CostoTotal,
		}
	}

	return lista
}

// Con "pagos" manda la lista; si no, medio_pago_id paga la compra entera.
func (f *Form) pagos() []compras.Pago {
	if f.Pagos == nil {
		if !si(f.Credito) && f.MedioPagoID != nil {
			return []compras.Pago{{MedioPagoID: *f.MedioPagoID}}
		}

		return nil
	}
	lista := make([]compras.Pago, len(f.Pagos))
	for i, p := range f.Pagos {
		lista[i] = compras.Pago{MedioPagoID: *p.MedioPagoID, Monto: p.Monto}
	}

	return lista
}

type ReembolsoForm struct {
	MedioPagoID *int64 `json:"medio_pago_id"`
	ACaja       *bool  `json:"a_caja"`
}

func (f *ReembolsoForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.MedioPagoID, rule.Required).Label("medio de pago"))
}

func (f *ReembolsoForm) reembolso() *compras.Reembolso {
	if f == nil {
		return nil
	}

	return &compras.Reembolso{MedioPagoID: *f.MedioPagoID, ACaja: si(f.ACaja)}
}

type LlegadaForm struct {
	Indice   *int     `json:"indice"`
	Cantidad *float64 `json:"cantidad"`
}

func (f *LlegadaForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Indice, rule.Required, rule.Min(0)),
		rule.Field(&f.Cantidad, rule.Required, respuesta.Positivo("cantidad"), rule.Max(999999.0)),
	)
}

// Sin líneas: llegó todo lo que faltaba.
type RecibirForm struct {
	ReferenciaExterna *string       `json:"referencia_externa"`
	Lineas            []LlegadaForm `json:"lineas"`
}

func (f *RecibirForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
		rule.Field(&f.Lineas, rule.Max(200)),
	)
}

// Sin reembolso, lo ya pagado queda por cobrarle al proveedor.
type FinalizarForm struct {
	Motivo    string         `json:"motivo"`
	Reembolso *ReembolsoForm `json:"reembolso"`
}

func (f *FinalizarForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Motivo, rule.Required, rule.Max(150)))
}

type DevueltaForm struct {
	LineaID  *int64   `json:"linea_id"`
	Cantidad *float64 `json:"cantidad"`
}

func (f *DevueltaForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.LineaID, rule.Required).Label("linea"),
		rule.Field(&f.Cantidad, rule.Required, respuesta.Positivo("cantidad"), rule.Max(999999.0)),
	)
}

type DevolverForm struct {
	ReferenciaExterna *string        `json:"referencia_externa"`
	Motivo            string         `json:"motivo"`
	Lineas            []DevueltaForm `json:"lineas"`
	Reembolso         *ReembolsoForm `json:"reembolso"`
}

func (f *DevolverForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
		rule.Field(&f.Motivo, rule.Required, rule.Max(150)),
		rule.Field(&f.Lineas, rule.Required, rule.Max(200)),
	)
}

type AnularForm struct {
	Motivo string `json:"motivo"`
}

func (f *AnularForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Motivo, rule.Required, rule.Max(150)))
}
