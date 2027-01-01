// Package ventas cobra, corrige y anula las ventas de una bodega.
package ventas

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"math"
	"slices"

	"app/acceso"
	"app/falla"
	"app/inquilino"
	"app/inventario"
	"app/models"
)

// Suelto es lo que se pesa o mide al momento.
type Suelto struct {
	Modo      string
	Valor     float64
	Redondear bool
}

// Linea es de un empaque (PresentacionID) o suelta (ProductoID y Suelto). Al
// corregir, LineaID señala una que la venta ya tenía.
type Linea struct {
	LineaID        *int64
	PresentacionID *int64
	Cantidad       *float64
	Precio         *float64
	ProductoID     *int64
	Suelto         *Suelto
	Descuento      *inventario.Descuento
	Regalo         bool
}

// Los productos tocados por una venta, con el stock que va quedando.
type productos map[int64]*models.Producto

func (p productos) ids() []int64 {
	ids := make([]int64, 0, len(p))
	for id := range p {
		ids = append(ids, id)
	}
	slices.Sort(ids)

	return ids
}

// Siempre en el mismo orden: dos ventas a la vez no se traban entre sí.
func cargar(ctx context.Context, destino productos, ids []int64, bloquear bool) error {
	var faltan []int64
	for _, id := range ids {
		if destino[id] == nil && !slices.Contains(faltan, id) {
			faltan = append(faltan, id)
		}
	}
	if len(faltan) == 0 {
		return nil
	}
	consulta := inquilino.Consulta[models.Producto](ctx).WhereIn("id", faltan).OrderBy("id")
	if bloquear {
		consulta = consulta.LockForUpdate()
	}
	lista, err := consulta.With("presentaciones").Get(ctx)
	for i := range lista {
		destino[lista[i].ID] = &lista[i]
	}

	return err
}

func presentacionDe(producto *models.Producto, id int64) *models.Presentacion {
	for i := range producto.Presentaciones {
		if producto.Presentaciones[i].ID == id {
			return &producto.Presentaciones[i]
		}
	}

	return nil
}

// Aplica las líneas sobre el stock en memoria. Cada una parte de lo que dejó la
// anterior y es todo o nada. Las claves son la posición que pidió la app.
func procesar(ctx context.Context, usuario *models.User, lineas []Linea, posiciones []int, bloquear bool, ya productos) ([]inventario.Resultado, productos, error) {
	productoDe := make([]int64, len(lineas))
	for i, linea := range lineas {
		campo := fmt.Sprintf("lineas.%d", posiciones[i])
		switch {
		case linea.PresentacionID != nil:
			p, err := inquilino.Consulta[models.Presentacion](ctx).Find(ctx, *linea.PresentacionID)
			if errors.Is(err, sql.ErrNoRows) {
				return nil, nil, falla.Campo(campo+".presentacion_id", "Esa presentación no existe.")
			}
			if err != nil {
				return nil, nil, err
			}
			productoDe[i] = p.ProductoID
		case linea.ProductoID != nil:
			productoDe[i] = *linea.ProductoID
		}
	}

	todos := productos{}
	for id, producto := range ya {
		todos[id] = producto
	}
	if err := cargar(ctx, todos, productoDe, bloquear); err != nil {
		return nil, nil, err
	}

	resultados := make([]inventario.Resultado, 0, len(lineas))
	for i, linea := range lineas {
		campo := fmt.Sprintf("lineas.%d", posiciones[i])
		producto := todos[productoDe[i]]
		if producto == nil {
			return nil, nil, falla.Campo(campo+".producto_id", "Ese producto no existe.")
		}
		if !producto.Activo {
			return nil, nil, falla.Campo(campo, producto.Nombre+" fue eliminado.")
		}

		resultado, err := calcularLinea(ctx, usuario, producto, linea)
		if motivo, ok := errors.AsType[inventario.Error](err); ok {
			return nil, nil, falla.Campo(campo, producto.Nombre+": "+motivo.Error())
		}
		if err != nil {
			return nil, nil, err
		}
		resultados = append(resultados, resultado)
	}

	return resultados, todos, nil
}

func calcularLinea(ctx context.Context, usuario *models.User, producto *models.Producto, linea Linea) (inventario.Resultado, error) {
	var vacio inventario.Resultado

	// El descuento y el regalo piden permiso.
	if linea.Descuento != nil || linea.Regalo {
		puede, err := acceso.Puede(ctx, usuario, "ventas.descontar")
		if err != nil {
			return vacio, err
		}
		if !puede {
			return vacio, inventario.Error("No tienes permiso para dar descuentos ni regalos.")
		}
	}

	if linea.Suelto != nil {
		return inventario.VenderSuelto(producto, linea.Suelto.Modo, linea.Suelto.Valor, linea.Suelto.Redondear,
			linea.Descuento, linea.Regalo)
	}

	var presentacion *models.Presentacion
	if linea.PresentacionID != nil {
		presentacion = presentacionDe(producto, *linea.PresentacionID)
	}
	if presentacion == nil {
		return vacio, inventario.Error("Esa presentación ya no existe.")
	}
	// Cobrar otro precio que el de la presentación necesita permiso.
	if linea.Precio != nil && math.Abs(*linea.Precio-presentacion.PrecioVenta) > 0.001 {
		puede, err := acceso.Puede(ctx, usuario, "ventas.rebajar")
		if err != nil {
			return vacio, err
		}
		if !puede {
			return vacio, inventario.Error("No tienes permiso para cambiar el precio.")
		}
	}
	cantidad := 0.0
	if linea.Cantidad != nil {
		cantidad = *linea.Cantidad
	}

	return inventario.Vender(producto, *presentacion, cantidad, linea.Precio, linea.Descuento, linea.Regalo)
}

// Un descuento a toda la venta: se reparte entre lo que se cobra, en proporción
// a lo que vale cada línea, para que cada una lleve su parte.
func repartir(ctx context.Context, usuario *models.User, resultados []inventario.Resultado, global inventario.Descuento) error {
	puede, err := acceso.Puede(ctx, usuario, "ventas.descontar")
	if err != nil {
		return err
	}
	if !puede {
		return falla.Campo("descuento", "No tienes permiso para dar descuentos ni regalos.")
	}

	var cobradas []int
	base := 0.0
	for i, r := range resultados {
		if !r.Regalo {
			cobradas = append(cobradas, i)
			base += r.Importe
		}
	}
	base = inventario.Redondear(base, 2)

	descuento, err := inventario.Rebaja(base, global)
	if err != nil {
		return falla.Campo("descuento", err.Error())
	}

	resto := descuento
	for posicion, i := range cobradas {
		parte := resto
		if posicion < len(cobradas)-1 {
			parte = inventario.Redondear(descuento*resultados[i].Importe/base, 2)
		}
		// Ninguna línea queda en cero por el reparto.
		parte = min(parte, inventario.Redondear(resultados[i].Importe-0.01, 2))
		resto = inventario.Redondear(resto-parte, 2)
		resultados[i] = resultados[i].ConDescuentoExtra(parte)
	}

	return nil
}

// Totales es lo que suman unas líneas.
type Totales struct {
	Total, Ganancia, Subtotal, Descuento, Regalos float64
}

func sumar(resultados []inventario.Resultado) Totales {
	var t Totales
	cobrado := 0.0
	for _, r := range resultados {
		t.Total += r.Importe
		if r.Ganancia != nil {
			t.Ganancia += *r.Ganancia
		}
		if r.Regalo {
			t.Regalos += r.Descuento
		} else {
			cobrado += r.Importe
			t.Descuento += r.Descuento
		}
	}
	t.Total = inventario.Redondear(t.Total, 2)
	t.Ganancia = inventario.Redondear(t.Ganancia, 2)
	t.Descuento = inventario.Redondear(t.Descuento, 2)
	t.Regalos = inventario.Redondear(t.Regalos, 2)
	t.Subtotal = inventario.Redondear(inventario.Redondear(cobrado, 2)+t.Descuento, 2)

	return t
}

// Que quede algo por cobrar: no todo puede ser regalo.
func exigirCobro(t Totales) error {
	if t.Total <= 0 {
		return falla.Campo("lineas", "Debe haber algo que cobrar: no todo puede ser regalo.")
	}

	return nil
}

// Las filas del kárdex de esas líneas.
func movimientos(resultados []inventario.Resultado, comun models.Movimiento) []models.Movimiento {
	filas := make([]models.Movimiento, len(resultados))
	for i, r := range resultados {
		fila := comun
		sunat := r.UnidadSunat
		igv := r.Producto.TipoIgv
		if r.TipoIgv != nil {
			igv = *r.TipoIgv
		}
		fila.ProductoID, fila.PresentacionID = r.Producto.ID, r.PresentacionID
		fila.ProductoNombre, fila.PresentacionNombre = r.Producto.Nombre, r.Presentacion
		fila.CodigoSunat, fila.TipoIgv = &sunat, &igv
		fila.Cantidad, fila.UnidadesBase, fila.Importe = r.Cantidad, r.UnidadesBase, r.Importe
		fila.Ganancia, fila.StockResultante = r.Ganancia, r.StockResultante
		fila.Suelto, fila.Descuento, fila.Regalo = r.Suelto, r.Descuento, r.Regalo
		filas[i] = fila
	}

	return filas
}
