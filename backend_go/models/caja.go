package models

import (
	"time"

	"go.laravel.com/db"
	"go.laravel.com/model"
)

// Dinero que entra o sale de la caja sin ser una venta.
const (
	Ingreso = "ingreso"
	Egreso  = "egreso"
)

// Cobro es lo vendido en un turno con un medio de pago.
type Cobro struct {
	Nombre   string  `json:"nombre"`
	Tipo     string  `json:"tipo"`
	Total    float64 `json:"total"`
	Cantidad int64   `json:"cantidad"`
}

// Caja es un turno de caja. Abierta es true o nulo: la base permite una sola
// abierta por bodega.
type Caja struct {
	model.Model

	ID            int64
	EmpresaID     int64
	Abierta       *bool
	MontoApertura float64
	AbiertaPor    *int64
	AbiertaEl     time.Time
	CerradaPor    *int64
	CerradaEl     *time.Time
	MontoEsperado *float64
	MontoContado  *float64
	Diferencia    *float64
	Observacion   *string
	CobrosCierre  *db.JSON[[]Cobro]
	CreatedAt     *time.Time
	UpdatedAt     *time.Time

	Movimientos []CajaMovimiento `model:"has_many,scope=Recientes"`
	Abrio       *User            `model:"belongs_to,foreign_key=abierta_por"`
	Cerro       *User            `model:"belongs_to,foreign_key=cerrada_por"`
}

func (Caja) TableName() string { return "cajas" }
func (Caja) DeEmpresa()        {}

// CajaMovimiento es un ingreso o egreso de efectivo.
type CajaMovimiento struct {
	model.Model

	ID                int64
	EmpresaID         int64
	CajaID            int64
	UsuarioID         *int64
	Tipo              string
	Monto             float64
	Motivo            string
	Fecha             time.Time
	ReferenciaExterna *string
	Automatico        bool
	AnuladoEl         *time.Time
	AnuladoPor        *int64

	Usuario *User `model:"belongs_to"`
}

func (CajaMovimiento) TableName() string { return "caja_movimientos" }
func (CajaMovimiento) DeEmpresa()        {}

func (CajaMovimiento) Recientes(q *model.Builder[CajaMovimiento]) *model.Builder[CajaMovimiento] {
	return q.OrderByDesc("id")
}
