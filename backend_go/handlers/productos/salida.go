// Package productos es el catálogo, el almacén y el kárdex de cada bodega.
package productos

import (
	"app/acceso"
	"app/models"
	"app/respuesta"

	"go.laravel.com/web"
)

// Relaciones que lleva un producto al responderse.
var relaciones = []string{"presentaciones", "categoria", "subcategoria", "marca", "submarca"}

type nombrado struct {
	ID     int64  `json:"id"`
	Nombre string `json:"nombre"`
}

type presentacion struct {
	ID           int64   `json:"id"`
	Nombre       string  `json:"nombre"`
	CodigoSunat  string  `json:"codigo_sunat"`
	Factor       float64 `json:"factor"`
	SeCompra     bool    `json:"se_compra"`
	SeVende      bool    `json:"se_vende"`
	PrecioVenta  float64 `json:"precio_venta"`
	CodigoBarras *string `json:"codigo_barras"`
}

type salida struct {
	ID             int64          `json:"id"`
	Nombre         string         `json:"nombre"`
	UnidadBase     string         `json:"unidad_base"`
	Simbolo        string         `json:"simbolo"`
	TipoIgv        string         `json:"tipo_igv"`
	Stock          float64        `json:"stock"`
	CostoPromedio  *float64       `json:"costo_promedio"`
	Categoria      *nombrado      `json:"categoria"`
	Subcategoria   *nombrado      `json:"subcategoria"`
	Marca          *nombrado      `json:"marca"`
	Submarca       *nombrado      `json:"submarca"`
	Presentaciones []presentacion `json:"presentaciones"`
}

// Los costos solo los ve quien puede ver ganancias o quien compra.
func veCostos(r *web.Request) (bool, error) {
	return acceso.Puede(r, models.CurrentUser(r), "ganancias.ver", "compras.crear")
}

func presentar(p *models.Producto, costos bool) salida {
	nombre := func(c *models.Clasificacion) *nombrado {
		if c == nil {
			return nil
		}

		return &nombrado{c.ID, c.Nombre}
	}
	s := salida{
		ID: p.ID, Nombre: p.Nombre, UnidadBase: p.UnidadBase, Simbolo: models.MedidaDe(p.UnidadBase).Simbolo,
		TipoIgv: p.TipoIgv, Stock: p.Stock,
		Categoria: nombre(p.Categoria), Subcategoria: nombre(p.Subcategoria),
		Marca: nombre(p.Marca), Submarca: nombre(p.Submarca),
		Presentaciones: []presentacion{},
	}
	if costos {
		s.CostoPromedio = &p.CostoPromedio
	}
	for _, x := range p.Presentaciones {
		s.Presentaciones = append(s.Presentaciones, presentacion{
			ID: x.ID, Nombre: x.Nombre, CodigoSunat: x.CodigoSunat, Factor: x.Factor, SeCompra: x.SeCompra,
			SeVende: x.SeVende, PrecioVenta: x.PrecioVenta, CodigoBarras: x.CodigoBarras,
		})
	}

	return s
}

// Movimiento es una línea del kárdex o de una venta.
type Movimiento struct {
	ID              int64    `json:"id"`
	Tipo            string   `json:"tipo"`
	Fecha           string   `json:"fecha"`
	ProductoID      int64    `json:"producto_id"`
	PresentacionID  *int64   `json:"presentacion_id"`
	Producto        string   `json:"producto"`
	UnidadBase      *string  `json:"unidad_base,omitzero"`
	Presentacion    string   `json:"presentacion"`
	Cantidad        float64  `json:"cantidad"`
	UnidadesBase    float64  `json:"unidades_base"`
	Importe         *float64 `json:"importe"`
	Ganancia        *float64 `json:"ganancia"`
	StockResultante float64  `json:"stock_resultante"`
	Suelto          bool     `json:"suelto"`
	Motivo          *string  `json:"motivo"`
	Descuento       float64  `json:"descuento"`
	Regalo          bool     `json:"regalo"`
}

// Permisos son los de quien pregunta sobre el dinero de un movimiento.
type Permisos struct{ Ganancias, Costos bool }

// PermisosDe los lee una vez por petición.
func PermisosDe(r *web.Request) (Permisos, error) {
	ganancias, err := acceso.Puede(r, models.CurrentUser(r), "ganancias.ver")
	if err != nil {
		return Permisos{}, err
	}
	costos, err := acceso.Puede(r, models.CurrentUser(r), "ganancias.ver", "compras.ver")

	return Permisos{Ganancias: ganancias, Costos: costos}, err
}

// PresentarMovimiento arma la línea según lo que puede ver quien pregunta.
func PresentarMovimiento(m models.Movimiento, puede Permisos) Movimiento {
	s := Movimiento{
		ID: m.ID, Tipo: m.Tipo, Fecha: m.Fecha.Format(respuesta.FechaHora), ProductoID: m.ProductoID,
		PresentacionID: m.PresentacionID, Producto: m.ProductoNombre, Presentacion: m.PresentacionNombre,
		Cantidad: m.Cantidad, UnidadesBase: m.UnidadesBase, StockResultante: m.StockResultante,
		Suelto: m.Suelto, Motivo: m.Motivo, Descuento: m.Descuento, Regalo: m.Regalo,
	}
	if m.Producto != nil {
		s.UnidadBase = &m.Producto.UnidadBase
	}
	// El importe de una compra o de un ajuste es un costo.
	if models.EsDeVenta(m.Tipo) || puede.Costos {
		s.Importe = &m.Importe
	}
	if puede.Ganancias {
		s.Ganancia = m.Ganancia
	}

	return s
}
