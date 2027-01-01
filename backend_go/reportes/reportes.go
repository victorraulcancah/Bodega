// Package reportes suma lo que vendió, ganó y compró la bodega.
package reportes

import (
	"context"

	"go.laravel.com/auth"
	"go.laravel.com/date"
	"go.laravel.com/db"

	"app/acceso"
	"app/caja"
	"app/cuentas"
	"app/inventario"
	"app/memoria"
	"app/models"
)

type Totales struct {
	Cantidad int64   `json:"cantidad"`
	Total    float64 `json:"total"`
	Ganancia float64 `json:"ganancia"`
}

type Dia struct {
	Fecha    string  `json:"fecha" db:"dia"`
	Total    float64 `json:"total"`
	Ganancia float64 `json:"ganancia"`
}

type PorProducto struct {
	ProductoID int64   `json:"producto_id"`
	Producto   string  `json:"producto"`
	UnidadBase string  `json:"unidad_base"`
	Unidades   float64 `json:"unidades"`
	Importe    float64 `json:"importe"`
	Ganancia   float64 `json:"ganancia"`
}

// Las consultas armadas a mano filtran la bodega por su cuenta.
func deLaBodega(ctx context.Context, q *db.Query, columna string) *db.Query {
	usuario := auth.User[models.User](ctx)
	switch {
	case usuario == nil || usuario.EsSuperAdmin():
		return q
	case usuario.EmpresaID == nil:
		return q.WhereRaw("1 = 0")
	}

	return q.WhereEq(columna, *usuario.EmpresaID)
}

func rango(q *db.Query, columna, desde, hasta string) *db.Query {
	return q.Where(columna, ">=", desde+" 00:00:00").Where(columna, "<=", hasta+" 23:59:59")
}

func vigentes(ctx context.Context, desde, hasta string) *db.Query {
	return rango(deLaBodega(ctx, db.Table("ventas"), "empresa_id").WhereNull("anulada_el"), "fecha", desde, hasta)
}

// Ventas son las vendidas entre dos fechas, sin las anuladas.
func Ventas(ctx context.Context, desde, hasta string) (Totales, error) {
	filas, err := vigentes(ctx, desde, hasta).
		SelectRaw("COUNT(*) cantidad, COALESCE(SUM(total), 0) total, COALESCE(SUM(ganancia), 0) ganancia").
		Get[Totales](ctx)
	if err != nil || len(filas) == 0 {
		return Totales{}, err
	}
	t := filas[0]
	t.Total, t.Ganancia = inventario.Redondear(t.Total, 2), inventario.Redondear(t.Ganancia, 2)

	return t, nil
}

// Compras es lo comprado entre dos fechas.
func Compras(ctx context.Context, desde, hasta string) (float64, error) {
	filas, err := rango(deLaBodega(ctx, db.Table("compras"), "empresa_id").WhereNull("anulada_el"), "fecha", desde, hasta).
		SelectRaw("COALESCE(SUM(total), 0) total").Get[struct{ Total float64 }](ctx)
	if err != nil || len(filas) == 0 {
		return 0, err
	}

	return inventario.Redondear(filas[0].Total, 2), nil
}

// VentasPorDia solo trae los días que vendieron.
func VentasPorDia(ctx context.Context, desde, hasta string) ([]Dia, error) {
	filas, err := vigentes(ctx, desde, hasta).
		SelectRaw("SUBSTR(CAST(fecha AS CHAR), 1, 10) dia, SUM(total) total, SUM(ganancia) ganancia").
		// Con el alias "fecha" MySQL agruparía por la columna, con su hora.
		GroupBy("dia").OrderBy("dia").Get[Dia](ctx)
	dias := []Dia{}
	for _, d := range filas {
		d.Total, d.Ganancia = inventario.Redondear(d.Total, 2), inventario.Redondear(d.Ganancia, 2)
		dias = append(dias, d)
	}

	return dias, err
}

// VentasPorProducto ordena por "ganancia" o por "importe".
func VentasPorProducto(ctx context.Context, desde, hasta, orden string, limite int) ([]PorProducto, error) {
	consulta := db.Table("movimientos").
		Join("ventas", "ventas.id", "=", "movimientos.venta_id").
		Join("productos", "productos.id", "=", "movimientos.producto_id").
		WhereEq("movimientos.tipo", models.MovVenta).
		WhereNull("ventas.anulada_el").
		WhereNull("movimientos.reemplazado_el")
	filas, err := rango(deLaBodega(ctx, consulta, "movimientos.empresa_id"), "ventas.fecha", desde, hasta).
		SelectRaw("movimientos.producto_id producto_id, productos.nombre producto, productos.unidad_base unidad_base, "+
			"SUM(movimientos.unidades_base) unidades, SUM(movimientos.importe) importe, "+
			"COALESCE(SUM(movimientos.ganancia), 0) ganancia").
		GroupBy("movimientos.producto_id", "productos.nombre", "productos.unidad_base").
		OrderByDesc(orden).Limit(limite).Get[PorProducto](ctx)
	lista := []PorProducto{}
	for _, p := range filas {
		p.Unidades = inventario.Redondear(p.Unidades, 3)
		p.Importe, p.Ganancia = inventario.Redondear(p.Importe, 2), inventario.Redondear(p.Ganancia, 2)
		lista = append(lista, p)
	}

	return lista, err
}

type Ganancias struct {
	Desde string `json:"desde"`
	Hasta string `json:"hasta"`
	Totales
	Costo       float64       `json:"costo"`
	PorDia      []Dia         `json:"por_dia"`
	PorProducto []PorProducto `json:"por_producto"`
}

// DeGanancias es el reporte de un periodo.
func DeGanancias(ctx context.Context, desde, hasta string) (*Ganancias, error) {
	totales, err := Ventas(ctx, desde, hasta)
	if err != nil {
		return nil, err
	}
	g := &Ganancias{
		Desde: desde, Hasta: hasta, Totales: totales,
		Costo: inventario.Redondear(totales.Total-totales.Ganancia, 2),
	}
	if g.PorDia, err = VentasPorDia(ctx, desde, hasta); err != nil {
		return nil, err
	}
	g.PorProducto, err = VentasPorProducto(ctx, desde, hasta, "ganancia", 50)

	return g, err
}

type DiaDeSemana struct {
	Fecha string  `json:"fecha"`
	Total float64 `json:"total"`
}

type MasVendido struct {
	Producto   string  `json:"producto"`
	UnidadBase string  `json:"unidad_base"`
	Unidades   float64 `json:"unidades"`
	Importe    float64 `json:"importe"`
}

// Resumen es la pantalla de inicio: lo que no puede ver quien pregunta va nulo.
type Resumen struct {
	VentasHoy         *float64 `json:"ventas_hoy"`
	CantidadVentasHoy *int64   `json:"cantidad_ventas_hoy"`
	GananciaHoy       *float64 `json:"ganancia_hoy"`
	ComprasHoy        *float64 `json:"compras_hoy"`
	// Nulo también con la caja cerrada.
	EnCaja     *float64       `json:"en_caja"`
	PorCobrar  *float64       `json:"por_cobrar"`
	PorPagar   *float64       `json:"por_pagar"`
	Semana     *[]DiaDeSemana `json:"semana"`
	MasVendido *[]MasVendido  `json:"mas_vendidos"`
}

// cifras es todo lo del resumen, sin mirar permisos: es igual para todos en la
// bodega y así se calcula una sola vez.
type cifras struct {
	Ventas    Totales       `json:"ventas"`
	Compras   float64       `json:"compras"`
	EnCaja    *float64      `json:"en_caja"`
	PorCobrar float64       `json:"por_cobrar"`
	PorPagar  float64       `json:"por_pagar"`
	Semana    []DiaDeSemana `json:"semana"`
	Vendidos  []MasVendido  `json:"vendidos"`
}

func calcular(ctx context.Context, usuario *models.User, hoy date.Date) (cifras, error) {
	desde, hasta := hoy.AddDays(-6).String(), hoy.String()
	var c cifras
	var err error
	if c.Ventas, err = Ventas(ctx, hasta, hasta); err != nil {
		return c, err
	}
	if c.Compras, err = Compras(ctx, hasta, hasta); err != nil {
		return c, err
	}
	estado, err := caja.Actual(ctx, usuario)
	if err != nil {
		return c, err
	}
	if estado != nil {
		c.EnCaja = &estado.Esperado
	}
	if c.PorCobrar, err = cuentas.Total(ctx, *usuario.EmpresaID, models.AbonoCobro); err != nil {
		return c, err
	}
	if c.PorPagar, err = cuentas.Total(ctx, *usuario.EmpresaID, models.AbonoPago); err != nil {
		return c, err
	}

	// Los siete días, también los que no vendieron.
	dias, err := VentasPorDia(ctx, desde, hasta)
	if err != nil {
		return c, err
	}
	totales := map[string]float64{}
	for _, d := range dias {
		totales[d.Fecha] = d.Total
	}
	c.Semana = []DiaDeSemana{}
	for atras := 6; atras >= 0; atras-- {
		fecha := hoy.AddDays(-atras).String()
		c.Semana = append(c.Semana, DiaDeSemana{fecha, totales[fecha]})
	}
	productos, err := VentasPorProducto(ctx, desde, hasta, "importe", 5)
	c.Vendidos = []MasVendido{}
	for _, p := range productos {
		c.Vendidos = append(c.Vendidos, MasVendido{p.Producto, p.UnidadBase, p.Unidades, p.Importe})
	}

	return c, err
}

// Del es el resumen de hoy para ese usuario: las cifras de la bodega, guardadas
// hasta que algo cambie, y de ellas solo lo que puede ver.
func Del(ctx context.Context, usuario *models.User) (*Resumen, error) {
	hoy := date.Today(ctx)
	c, err := memoria.Recordar(ctx, *usuario.EmpresaID, "resumen:"+hoy.String(), func(ctx context.Context) (cifras, error) {
		return calcular(ctx, usuario, hoy)
	})
	if err != nil {
		return nil, err
	}
	var fallo error
	puede := func(permiso string) bool {
		si, err := acceso.Puede(ctx, usuario, permiso)
		if err != nil {
			fallo = err
		}

		return si
	}

	r := &Resumen{}
	if puede("ventas.ver") {
		r.VentasHoy, r.CantidadVentasHoy = &c.Ventas.Total, &c.Ventas.Cantidad
		r.Semana, r.MasVendido = &c.Semana, &c.Vendidos
	}
	if puede("ganancias.ver") {
		r.GananciaHoy = &c.Ventas.Ganancia
	}
	if puede("compras.ver") {
		r.ComprasHoy = &c.Compras
	}
	if puede("caja.ver") {
		r.EnCaja = c.EnCaja
	}
	if puede("cuentas-por-cobrar.ver") {
		r.PorCobrar = &c.PorCobrar
	}
	if puede("cuentas-por-pagar.ver") {
		r.PorPagar = &c.PorPagar
	}

	return r, fallo
}
