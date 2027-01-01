package models

import (
	"time"

	"go.laravel.com/date"
	"go.laravel.com/db"
	"go.laravel.com/model"
)

// Las siguientes se guardan como JSON dentro de la compra.

// PorLlegar es una línea comprada que todavía no está en el almacén.
type PorLlegar struct {
	PresentacionID int64   `json:"presentacion_id"`
	Cantidad       float64 `json:"cantidad"`
	CostoTotal     float64 `json:"costo_total"`
	Producto       string  `json:"producto"`
	Presentacion   string  `json:"presentacion"`
	// Lo que se pidió al comprar.
	Pedido *float64 `json:"pedido"`
}

// PagoDeCompra es lo pagado con un método al comprar.
type PagoDeCompra struct {
	MedioPagoID int64   `json:"medio_pago_id"`
	Nombre      string  `json:"nombre"`
	Tipo        string  `json:"tipo"`
	Monto       float64 `json:"monto"`
}

type Recepcion struct {
	Referencia *string `json:"referencia"`
	Fecha      string  `json:"fecha"`
	UsuarioID  int64   `json:"usuario_id"`
}

type NoLlego struct {
	Producto     string  `json:"producto"`
	Presentacion string  `json:"presentacion"`
	Cantidad     float64 `json:"cantidad"`
	Importe      float64 `json:"importe"`
}

// Reembolso es el dinero que devolvió el proveedor.
type Reembolso struct {
	Medio            string `json:"medio"`
	CajaMovimientoID *int64 `json:"caja_movimiento_id"`
	Fecha            string `json:"fecha"`
}

type LineaDevuelta struct {
	LineaID  int64   `json:"linea_id"`
	Cantidad float64 `json:"cantidad"`
}

// Devolucion es mercadería que no llegó o que se regresó.
type Devolucion struct {
	Fecha     string  `json:"fecha"`
	UsuarioID int64   `json:"usuario_id"`
	Valor     float64 `json:"valor"`
	// Lo que bajó la deuda y lo que queda por cobrarle al proveedor.
	DeDeuda    float64         `json:"de_deuda"`
	PorCobrar  float64         `json:"por_cobrar"`
	Reembolso  *Reembolso      `json:"reembolso"`
	Tipo       string          `json:"tipo"`
	Motivo     string          `json:"motivo"`
	Referencia *string         `json:"referencia,omitzero"`
	Lineas     []LineaDevuelta `json:"lineas,omitzero"`
}

type Compra struct {
	model.Model

	ID                int64
	EmpresaID         int64
	UsuarioID         *int64
	ProveedorID       *int64
	Fecha             time.Time
	Total             float64
	ReferenciaExterna *string
	AnuladaEl         *time.Time
	AnuladaPor        *int64
	MotivoAnulacion   *string
	MedioPagoID       *int64
	MedioPagoNombre   *string
	MedioPagoTipo     *string
	CajaMovimientoID  *int64
	// Lo que falta que llegue; nulo: no se espera nada más.
	PorRecibir   *db.JSON[[]PorLlegar]
	RecibidaEl   *time.Time
	Pagos        *db.JSON[[]PagoDeCompra]
	Recepciones  *db.JSON[[]Recepcion]
	NoLlego      *db.JSON[[]NoLlego]
	Devoluciones *db.JSON[[]Devolucion]
	CreatedAt    *time.Time
	UpdatedAt    *time.Time

	Lineas    []Movimiento `model:"has_many,scope=DeCompra"`
	Proveedor *Contacto    `model:"belongs_to,foreign_key=proveedor_id"`
	Deuda     *Deuda       `model:"has_one"`
	Anulador  *User        `model:"belongs_to,foreign_key=anulada_por"`
}

func (Compra) TableName() string { return "compras" }
func (Compra) DeEmpresa()        {}

// DeCompra son las líneas que entraron, sin las que las deshacen.
func (Movimiento) DeCompra(q *model.Builder[Movimiento]) *model.Builder[Movimiento] {
	return q.WhereEq("tipo", MovCompra).OrderBy("id")
}

// Deuda es algo que la bodega le debe a un proveedor.
type Deuda struct {
	model.Model

	ID          int64
	EmpresaID   int64
	ProveedorID int64
	CompraID    *int64
	UsuarioID   *int64
	Concepto    string
	Monto       float64
	Fecha       time.Time
	Vence       *date.Date
	AnuladaEl   *time.Time
	CreatedAt   *time.Time
	UpdatedAt   *time.Time

	Proveedor *Contacto `model:"belongs_to,foreign_key=proveedor_id"`
	Abonos    []Abono   `model:"has_many,scope=Vigentes"`
}

func (Deuda) TableName() string { return "deudas" }
func (Deuda) DeEmpresa()        {}

// Pagado es lo abonado. Pide los abonos cargados.
func (d Deuda) Pagado() float64 {
	total := 0.0
	for _, abono := range d.Abonos {
		total += abono.Monto
	}

	return total
}
