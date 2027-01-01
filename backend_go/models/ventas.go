package models

import (
	"fmt"
	"time"

	"go.laravel.com/db"
	"go.laravel.com/model"
)

// Cómo se comporta un medio de pago.
const (
	// Entra a la caja; se indica con cuánto paga y se da vuelto.
	Efectivo = "efectivo"
	// Yape, Plin, tarjeta: no entra a la caja.
	Digital = "digital"
	// Fiado: se anota quién debe.
	Credito = "credito"
)

var TiposDePago = []string{Efectivo, Digital, Credito}

type MedioPago struct {
	model.Model

	ID        int64      `json:"id"`
	EmpresaID int64      `json:"-"`
	Nombre    string     `json:"nombre"`
	Tipo      string     `json:"tipo"`
	Detalle   *string    `json:"detalle"`
	Activo    bool       `json:"activo"`
	CreatedAt *time.Time `json:"-"`
	UpdatedAt *time.Time `json:"-"`
}

func (MedioPago) TableName() string { return "medios_pago" }
func (MedioPago) DeEmpresa()        {}

// Venta es una nota de venta ya cobrada.
type Venta struct {
	model.Model

	ID                int64
	EmpresaID         int64
	UsuarioID         *int64
	CajaID            *int64
	Numero            int64
	Fecha             time.Time
	MedioPagoID       *int64
	MedioPagoNombre   string
	MedioPagoTipo     string
	Recibido          *float64
	Vuelto            float64
	Cliente           *string
	ClienteID         *int64
	Total             float64
	Ganancia          float64
	ReferenciaExterna *string
	AnuladaEl         *time.Time
	AnuladaPor        *int64
	MotivoAnulacion   *string
	CreatedAt         *time.Time
	UpdatedAt         *time.Time

	Lineas       []Movimiento  `model:"has_many,scope=DeVenta"`
	Abonos       []Abono       `model:"has_many,scope=Vigentes"`
	Cambios      []VentaCambio `model:"has_many,scope=EnOrden"`
	Comprobantes []Comprobante `model:"has_many,scope=EnOrden"`
	Anulador     *User         `model:"belongs_to,foreign_key=anulada_por"`
}

func (Venta) TableName() string { return "ventas" }
func (Venta) DeEmpresa()        {}

// NumeroCompleto es el número interno; no es un comprobante de SUNAT.
func (v Venta) NumeroCompleto() string { return fmt.Sprintf("NV-%06d", v.Numero) }

// Pagado es lo cobrado de lo fiado. Pide los abonos cargados.
func (v Venta) Pagado() float64 {
	total := 0.0
	for _, abono := range v.Abonos {
		total += abono.Monto
	}

	return total
}

// Foto es cómo estaba una venta antes de corregirla.
type Foto struct {
	Total     float64     `json:"total"`
	MedioPago string      `json:"medio_pago"`
	Cliente   *string     `json:"cliente"`
	Lineas    []FotoLinea `json:"lineas"`
}

type FotoLinea struct {
	ProductoNombre     string  `json:"producto_nombre"`
	PresentacionNombre string  `json:"presentacion_nombre"`
	Cantidad           float64 `json:"cantidad"`
	Importe            float64 `json:"importe"`
}

type VentaCambio struct {
	model.Model

	ID                int64
	EmpresaID         int64
	VentaID           int64
	UsuarioID         *int64
	Antes             db.JSON[Foto]
	ReferenciaExterna *string
	Fecha             time.Time

	Usuario *User `model:"belongs_to"`
}

func (VentaCambio) TableName() string { return "venta_cambios" }
func (VentaCambio) DeEmpresa()        {}

func (VentaCambio) EnOrden(q *model.Builder[VentaCambio]) *model.Builder[VentaCambio] {
	return q.OrderBy("id")
}

// Comprobante tiene solo los datos que se listan: el XML y el CDR pesan. La
// emisión llega con la facturación.
type Comprobante struct {
	model.Model

	ID           int64
	EmpresaID    int64
	VentaID      *int64
	AfectadoID   *int64
	TipoDoc      string
	Serie        string
	Numero       int64
	Estado       string
	Total        float64
	SunatMensaje *string
}

func (Comprobante) TableName() string { return "comprobantes" }
func (Comprobante) DeEmpresa()        {}

func (Comprobante) EnOrden(q *model.Builder[Comprobante]) *model.Builder[Comprobante] {
	return q.OrderBy("id")
}
