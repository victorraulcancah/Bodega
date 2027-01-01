package models

import (
	"time"

	"go.laravel.com/model"
)

const (
	Cliente   = "cliente"
	Proveedor = "proveedor"
)

const (
	// Un cliente paga lo fiado.
	AbonoCobro = "cobro"
	// La bodega paga a un proveedor.
	AbonoPago = "pago"
)

// Contacto es un cliente o un proveedor de la bodega.
type Contacto struct {
	model.Model

	ID            int64
	EmpresaID     int64
	Tipo          string
	Nombre        string
	Documento     *string
	Telefono      *string
	Direccion     *string
	LimiteCredito *float64
	Activo        bool
	CreatedAt     *time.Time
	UpdatedAt     *time.Time
}

func (Contacto) TableName() string { return "contactos" }
func (Contacto) DeEmpresa()        {}

// Abono es un pago a cuenta de una venta fiada o de una deuda.
type Abono struct {
	model.Model

	ID                int64
	EmpresaID         int64
	Tipo              string
	VentaID           *int64
	DeudaID           *int64
	Monto             float64
	MedioPagoID       *int64
	MedioPagoNombre   string
	MedioPagoTipo     string
	DeAnticipo        bool
	CajaMovimientoID  *int64
	UsuarioID         *int64
	Fecha             time.Time
	ReferenciaExterna *string
	AnuladoEl         *time.Time
	AnuladoPor        *int64

	MovimientoCaja *CajaMovimiento `model:"belongs_to,foreign_key=caja_movimiento_id"`
}

func (Abono) TableName() string { return "abonos" }
func (Abono) DeEmpresa()        {}

func (Abono) Vigentes(q *model.Builder[Abono]) *model.Builder[Abono] {
	return q.WhereNull("anulado_el").OrderBy("id")
}

// Anticipo es plata que un cliente deja por adelantado; en negativo, la que se
// le devolvió.
type Anticipo struct {
	model.Model

	ID                int64
	EmpresaID         int64
	ClienteID         int64
	Monto             float64
	MedioPagoID       *int64
	MedioPagoNombre   string
	MedioPagoTipo     string
	CajaMovimientoID  *int64
	UsuarioID         *int64
	Fecha             time.Time
	ReferenciaExterna *string
}

func (Anticipo) TableName() string { return "anticipos" }
func (Anticipo) DeEmpresa()        {}
