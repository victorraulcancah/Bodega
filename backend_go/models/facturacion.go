package models

import (
	"fmt"
	"time"

	"go.laravel.com/crypt"
	"go.laravel.com/date"
	"go.laravel.com/db"
	"go.laravel.com/model"

	"app/facturacion"
)

// Comprobante es una boleta, factura o nota electrónica.
type Comprobante struct {
	model.Model

	ID                int64
	EmpresaID         int64
	UsuarioID         *int64
	VentaID           *int64
	Entorno           string
	TipoDoc           string
	Serie             string
	Numero            int64
	FechaEmision      time.Time
	Moneda            string `db:",default"`
	ClienteTipoDoc    string
	ClienteNumDoc     string
	ClienteNombre     string
	ClienteDireccion  *string
	OpGravadas        float64
	OpExoneradas      float64
	OpInafectas       float64
	OpGratuitas       float64
	IgvGratuitas      float64 `db:"igv_gratuitas"`
	Igv               float64 `db:"igv"`
	Total             float64
	FormaPago         string `db:",default"`
	Cuotas            *db.JSON[[]facturacion.Cuota]
	AfectadoID        *int64
	MotivoCodigo      *string
	MotivoDescripcion *string
	ReferenciaExterna *string
	NombreArchivo     *string
	Hash              *string
	Xml               *string `db:"xml"`
	Estado            string  `db:",default"`
	SunatCodigo       *string
	SunatMensaje      *string
	SunatNotas        *db.JSON[[]string]
	Cdr               *string `db:"cdr"`
	EnviadoAt         *time.Time
	CreatedAt         *time.Time
	UpdatedAt         *time.Time

	Detalles []ComprobanteDetalle `model:"has_many"`
	Afectado *Comprobante         `model:"belongs_to,foreign_key=afectado_id"`
}

func (Comprobante) TableName() string { return "comprobantes" }
func (Comprobante) DeEmpresa()        {}

func (Comprobante) EnOrden(q *model.Builder[Comprobante]) *model.Builder[Comprobante] {
	return q.OrderBy("id")
}

// NumeroCompleto es como se lee: «B001-25».
func (c Comprobante) NumeroCompleto() string { return fmt.Sprintf("%s-%d", c.Serie, c.Numero) }

// Valido dice si SUNAT lo aceptó, con observaciones o sin ellas.
func (c Comprobante) Valido() bool {
	return c.Estado == facturacion.Aceptado || c.Estado == facturacion.Observado
}

type ComprobanteDetalle struct {
	model.Model

	ID             int64
	ComprobanteID  int64
	Codigo         *string
	Descripcion    string
	Unidad         string
	Cantidad       float64
	PrecioUnitario float64
	ValorUnitario  float64
	ValorGratuito  *float64
	Afectacion     string
	Base           float64
	Igv            float64 `db:"igv"`
	Total          float64
}

func (ComprobanteDetalle) TableName() string { return "comprobante_detalles" }

// Serie guarda por qué número va cada serie, en pruebas y en producción.
type Serie struct {
	model.Model

	ID           int64
	EmpresaID    int64
	Entorno      string
	TipoDoc      string
	Serie        string
	UltimoNumero int64
	CreatedAt    *time.Time
	UpdatedAt    *time.Time
}

func (Serie) TableName() string { return "series" }
func (Serie) DeEmpresa()        {}

// ConfiguracionSunat son los datos con los que la bodega emite. La clave SOL y
// el certificado van cifrados con la APP_KEY y nunca salen en una respuesta.
type ConfiguracionSunat struct {
	model.Model

	ID                 int64
	EmpresaID          int64
	RazonSocial        string
	NombreComercial    *string
	Direccion          string
	Ubigeo             string
	Departamento       string
	Provincia          string
	Distrito           string
	UsuarioSol         crypt.Encrypted[string]
	ClaveSol           crypt.Encrypted[string]
	Certificado        crypt.Encrypted[string]
	CertificadoTitular *string
	CertificadoVence   date.Date
	CertificadoHuella  string
	Entorno            string `db:",default"`
	CreatedAt          *time.Time
	UpdatedAt          *time.Time
}

func (ConfiguracionSunat) TableName() string { return "configuraciones_sunat" }
func (ConfiguracionSunat) DeEmpresa()        {}
