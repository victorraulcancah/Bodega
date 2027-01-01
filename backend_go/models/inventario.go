package models

import (
	"slices"
	"time"

	"go.laravel.com/model"
)

// Unidades en las que se cuenta el stock: la más pequeña que se vende.
const (
	Unidad    = "unidad"
	Kilogramo = "kilogramo"
	Litro     = "litro"
	Metro     = "metro"
)

var Unidades = []string{Unidad, Kilogramo, Litro, Metro}

// Medida es cómo se nombra y declara una unidad base.
type Medida struct {
	Nombre, Simbolo, CodigoSunat string
	// La medida chica: gramos, mililitros o centímetros.
	Chica     string
	PorUnidad float64
}

var medidas = map[string]Medida{
	Unidad:    {"Unidad", "und", "NIU", "unidades", 1},
	Kilogramo: {"Kilo", "kg", "KGM", "gramos", 1000},
	Litro:     {"Litro", "L", "LTR", "mililitros", 1000},
	Metro:     {"Metro", "m", "MTR", "centímetros", 100},
}

func MedidaDe(unidad string) Medida { return medidas[unidad] }

// Fraccionable dice si se puede vender en decimales (1.250 kg).
func Fraccionable(unidad string) bool { return unidad != Unidad }

// Tipos de movimiento del kárdex.
const (
	MovCompra          = "compra"
	MovVenta           = "venta"
	MovAnulacionVenta  = "anulacion_venta"
	MovAnulacionCompra = "anulacion_compra"
	MovAjuste          = "ajuste"
	MovCorreccionVenta = "correccion_venta"
)

var TiposDeMovimiento = []string{MovCompra, MovVenta, MovAnulacionVenta, MovAnulacionCompra, MovAjuste, MovCorreccionVenta}

// EsDeVenta dice si su importe es dinero de venta, visible para quien vende.
func EsDeVenta(tipo string) bool {
	return slices.Contains([]string{MovVenta, MovAnulacionVenta, MovCorreccionVenta}, tipo)
}

// Clasificacion es una marca o categoría; las que tienen padre son hijas.
type Clasificacion struct {
	model.Model

	ID        int64
	EmpresaID int64
	Tipo      string
	PadreID   *int64
	Nombre    string
	CreatedAt *time.Time
	UpdatedAt *time.Time
}

func (Clasificacion) TableName() string { return "clasificaciones" }
func (Clasificacion) DeEmpresa()        {}

type Producto struct {
	model.Model

	ID             int64
	EmpresaID      int64
	Nombre         string
	CategoriaID    *int64
	SubcategoriaID *int64
	MarcaID        *int64
	SubmarcaID     *int64
	UnidadBase     string
	TipoIgv        string
	Stock          float64
	CostoPromedio  float64
	Activo         bool
	CreatedAt      *time.Time
	UpdatedAt      *time.Time

	Presentaciones []Presentacion `model:"has_many,scope=Ordenadas"`
	Categoria      *Clasificacion `model:"belongs_to"`
	Subcategoria   *Clasificacion `model:"belongs_to"`
	Marca          *Clasificacion `model:"belongs_to"`
	Submarca       *Clasificacion `model:"belongs_to"`
}

func (Producto) TableName() string { return "productos" }
func (Producto) DeEmpresa()        {}

// Presentacion es una forma de comprar o vender: "Saco 50 kg", "Caja x 48".
type Presentacion struct {
	model.Model

	ID           int64
	EmpresaID    int64
	ProductoID   int64
	Nombre       string
	CodigoSunat  string
	Factor       float64
	SeCompra     bool
	SeVende      bool
	PrecioVenta  float64
	CodigoBarras *string
	CreatedAt    *time.Time
	UpdatedAt    *time.Time
}

func (Presentacion) TableName() string { return "presentaciones" }
func (Presentacion) DeEmpresa()        {}

func (Presentacion) Ordenadas(q *model.Builder[Presentacion]) *model.Builder[Presentacion] {
	return q.OrderBy("factor").OrderBy("id")
}

// EsBase dice si es la presentación de la propia unidad ("Kilo", "Unidad").
func (p Presentacion) EsBase() bool { return p.Factor > 0.9995 && p.Factor < 1.0005 }

// Movimiento es una línea del kárdex.
type Movimiento struct {
	model.Model

	ID                 int64
	EmpresaID          int64
	ProductoID         int64
	PresentacionID     *int64
	UsuarioID          *int64
	CompraID           *int64
	VentaID            *int64
	Tipo               string
	Fecha              time.Time
	ProductoNombre     string
	PresentacionNombre string
	CodigoSunat        *string
	TipoIgv            *string
	Cantidad           float64
	UnidadesBase       float64
	Importe            float64
	Ganancia           *float64
	StockResultante    float64
	Suelto             bool
	Motivo             *string
	ReemplazadoEl      *time.Time
	Descuento          float64
	Regalo             bool

	Producto *Producto `model:"belongs_to"`
}

func (Movimiento) TableName() string { return "movimientos" }
func (Movimiento) DeEmpresa()        {}

// DeVenta son las líneas vigentes de una venta, sin lo que se corrigió.
func (Movimiento) DeVenta(q *model.Builder[Movimiento]) *model.Builder[Movimiento] {
	return q.WhereEq("tipo", MovVenta).WhereNull("reemplazado_el").OrderBy("id")
}
