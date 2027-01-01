// Package inventario son las reglas de stock, costo y precio. No guardan nada:
// cambian el stock y el costo del producto en memoria y devuelven lo que pasó.
package inventario

import (
	"fmt"
	"math"
	"strconv"
	"strings"

	"app/models"
)

// Margen para comparar cantidades con decimales.
const tolerancia = 0.0005

// Error es una compra o venta que no se puede hacer, con el motivo a mostrar.
type Error string

func (e Error) Error() string { return string(e) }

// Redondear redondea como PHP: la mitad se aleja de cero.
func Redondear(v float64, decimales int) float64 {
	escala := math.Pow10(decimales)
	x := v * escala
	// 1.005*100 da 100.49999999999999: se corrige antes de redondear.
	x = math.Round(x*1e7) / 1e7

	return math.Round(x) / escala
}

// Descuento es un monto o un porcentaje.
type Descuento struct {
	Tipo  string
	Valor float64
}

// Resultado es lo que pasa (o pasaría) con una línea.
type Resultado struct {
	Producto        *models.Producto
	Presentacion    string
	Cantidad        float64
	UnidadesBase    float64
	Importe         float64
	StockResultante float64
	CostoPromedio   float64
	Ganancia        *float64
	Suelto          bool
	// Cómo se calculó el precio de lo suelto.
	Regla *string
	// Código de unidad de SUNAT (NIU, KGM…).
	UnidadSunat    string
	PresentacionID *int64
	// Solo al corregir: si la línea declara otro IGV que el producto.
	TipoIgv *string
	// Lo que se rebajó, o lo que vale lo regalado.
	Descuento float64
	Regalo    bool
}

// ConDescuentoExtra cobra menos y gana menos.
func (r Resultado) ConDescuentoExtra(extra float64) Resultado {
	r.Importe = Redondear(r.Importe-extra, 2)
	if r.Ganancia != nil {
		ganancia := Redondear(*r.Ganancia-extra, 2)
		r.Ganancia = &ganancia
	}
	r.Descuento = Redondear(r.Descuento+extra, 2)

	return r
}

// Vender cobra empaques o unidades. Sin precio usa el de la presentación.
func Vender(producto *models.Producto, p models.Presentacion, cantidad float64, precio *float64, descuento *Descuento, regalo bool) (Resultado, error) {
	if !p.SeVende {
		return Resultado{}, Error(`"` + p.Nombre + `" no se vende.`)
	}
	if err := validarCantidad(producto, p, cantidad); err != nil {
		return Resultado{}, err
	}

	cobra := p.PrecioVenta
	if precio != nil {
		cobra = *precio
	}
	if cobra <= 0 {
		return Resultado{}, Error("Falta el precio de venta.")
	}

	importe, rebaja, err := descontar(Redondear(cantidad*cobra, 2), descuento, regalo)
	if err != nil {
		return Resultado{}, err
	}

	return sacar(producto, salida{
		presentacion: p.Nombre, presentacionID: &p.ID, unidadSunat: p.CodigoSunat,
		cantidad: cantidad, salen: Redondear(cantidad*p.Factor, 3), importe: importe,
		descuento: rebaja, regalo: regalo,
	})
}

// VenderSuelto pesa o mide al momento. El valor son kilos, gramos o soles según
// el modo.
func VenderSuelto(producto *models.Producto, modo string, valor float64, redondear bool, descuento *Descuento, regalo bool) (Resultado, error) {
	suelta := presentacionSuelta(producto)
	if suelta == nil {
		return Resultado{}, Error("Este producto no se vende suelto.")
	}

	var unidades, importe float64
	var regla string
	medida := models.MedidaDe(producto.UnidadBase)
	switch modo {
	case "medida":
		unidades = valor
		importe, regla = cobrar(producto, suelta, valor, redondear)
	case "chica":
		if math.Abs(valor-math.Round(valor)) > 0.00001 {
			return Resultado{}, Error("Escribe " + medida.Chica + " enteros.")
		}
		unidades = valor / medida.PorUnidad
		importe, regla = cobrar(producto, suelta, unidades, redondear)
	case "monto":
		if valor <= 0 {
			return Resultado{}, Error("Escribe cuánto pide el cliente.")
		}
		unidades = math.Floor(valor/suelta.PrecioVenta*medida.PorUnidad+0.000001) / medida.PorUnidad
		importe, regla = valor, "lo que alcanza con ese monto"
	}

	unidades = Redondear(unidades, 3)
	if unidades <= 0 {
		return Resultado{}, Error("Escribe una cantidad mayor que cero.")
	}
	if importe <= 0 {
		return Resultado{}, Error("Sale en S/ 0.00: vende un poco más.")
	}

	cobrado, rebaja, err := descontar(Redondear(importe, 2), descuento, regalo)
	if err != nil {
		return Resultado{}, err
	}

	return sacar(producto, salida{
		presentacion: suelta.Nombre, presentacionID: &suelta.ID,
		// Lo suelto se declara en la unidad que se pesó o midió.
		unidadSunat: medida.CodigoSunat,
		cantidad:    unidades, salen: unidades, importe: cobrado,
		suelto: true, regla: &regla, descuento: rebaja, regalo: regalo,
	})
}

// Rebaja es cuánto es el descuento sobre un valor. No puede llegar a todo el
// valor: eso es un regalo.
func Rebaja(valor float64, d Descuento) (float64, error) {
	var rebaja float64
	if d.Tipo == "porcentaje" {
		if d.Valor <= 0 || d.Valor >= 100 {
			return 0, Error("El porcentaje va de 0 a 100 sin llegar a 100: para no cobrar usa regalo.")
		}
		rebaja = Redondear(valor*d.Valor/100, 2)
	} else {
		rebaja = Redondear(d.Valor, 2)
	}

	if rebaja <= 0 || rebaja >= valor-0.001 {
		return 0, Error(fmt.Sprintf("El descuento debe ser menor que lo que vale (S/ %s).", Soles(valor)))
	}

	return rebaja, nil
}

// Un regalo no se cobra: lo rebajado es todo su valor.
func descontar(valor float64, d *Descuento, regalo bool) (importe, rebaja float64, err error) {
	if regalo {
		if d != nil {
			return 0, 0, Error("Un regalo no lleva descuento.")
		}

		return 0, valor, nil
	}
	if d == nil {
		return valor, 0, nil
	}

	rebaja, err = Rebaja(valor, *d)
	if err != nil {
		return 0, 0, err
	}

	return Redondear(valor-rebaja, 2), rebaja, nil
}

// Recontar corrige cuántas se llevó de una línea ya vendida: mantiene el precio
// cobrado (o el nuevo) y el costo de aquella venta. La línea anterior ya debe
// haber vuelto al stock con Devolver.
func Recontar(producto *models.Producto, linea models.Movimiento, cantidad, precio float64) (Resultado, error) {
	factor := linea.UnidadesBase / linea.Cantidad
	// Solo lo suelto a granel admite decimales; empaques y unidades van enteros.
	admiteDecimales := models.Fraccionable(producto.UnidadBase) && math.Abs(factor-1) < tolerancia

	if cantidad <= 0 {
		return Resultado{}, Error("Escribe una cantidad mayor que cero.")
	}
	if !admiteDecimales && math.Abs(cantidad-math.Round(cantidad)) > tolerancia/10 {
		return Resultado{}, Error(`"` + linea.PresentacionNombre + `" se cuenta en números enteros.`)
	}

	unidades := Redondear(cantidad*factor, 3)
	costo := CostoVendido(linea)
	valor := producto.Stock*producto.CostoPromedio - unidades*costo

	unidadSunat := "NIU"
	if linea.CodigoSunat != nil {
		unidadSunat = *linea.CodigoSunat
	}
	resultado, err := sacar(producto, salida{
		presentacion: linea.PresentacionNombre, presentacionID: linea.PresentacionID, unidadSunat: unidadSunat,
		cantidad: cantidad, salen: unidades, importe: Redondear(cantidad*precio, 2),
		costo: &costo, tipoIgv: linea.TipoIgv,
		// Lo rebajado o regalado sigue en la misma proporción.
		descuento: Redondear(cantidad*linea.Descuento/linea.Cantidad, 2), regalo: linea.Regalo,
	})
	if err != nil {
		return Resultado{}, err
	}

	// Sale al costo con el que había vuelto: el promedio queda como estaba.
	if producto.Stock > 0 && valor > 0 {
		producto.CostoPromedio = Redondear(valor/producto.Stock, 6)
	}

	return resultado, nil
}

// CostoVendido es lo que costó cada unidad base de una línea vendida.
func CostoVendido(linea models.Movimiento) float64 {
	ganancia := 0.0
	if linea.Ganancia != nil {
		ganancia = *linea.Ganancia
	}

	return max(0, (linea.Importe-ganancia)/linea.UnidadesBase)
}

// Devolver regresa al stock lo de una venta anulada, al costo de entonces.
func Devolver(producto *models.Producto, unidades, costo float64) {
	stock := Redondear(producto.Stock+unidades, 3)
	valor := producto.Stock*producto.CostoPromedio + unidades*max(0, costo)
	producto.CostoPromedio = Redondear(valor/stock, 6)
	producto.Stock = stock
}

// La presentación con la que se vende suelto (el precio por kilo), si la hay.
func presentacionSuelta(producto *models.Producto) *models.Presentacion {
	if !models.Fraccionable(producto.UnidadBase) {
		return nil
	}
	for i, p := range producto.Presentaciones {
		if p.EsBase() && p.SeVende && p.PrecioVenta > 0 {
			return &producto.Presentaciones[i]
		}
	}

	return nil
}

func validarCantidad(producto *models.Producto, p models.Presentacion, cantidad float64) error {
	if cantidad <= 0 {
		return Error("Escribe una cantidad mayor que cero.")
	}
	// Solo lo suelto a granel admite decimales; empaques y unidades van enteros.
	admiteDecimales := models.Fraccionable(producto.UnidadBase) && p.EsBase()
	if !admiteDecimales && math.Abs(cantidad-math.Round(cantidad)) > tolerancia/10 {
		return Error(`"` + p.Nombre + `" se cuenta en números enteros.`)
	}

	return nil
}

type salida struct {
	presentacion, unidadSunat string
	presentacionID            *int64
	cantidad, salen, importe  float64
	descuento                 float64
	suelto, regalo            bool
	regla, tipoIgv            *string
	costo                     *float64
}

func sacar(producto *models.Producto, s salida) (Resultado, error) {
	if s.salen > producto.Stock+tolerancia {
		simbolo := models.MedidaDe(producto.UnidadBase).Simbolo

		return Resultado{}, Error(fmt.Sprintf("No alcanza el stock: hay %s %s y se necesitan %s.",
			cantidad(producto.Stock), simbolo, cantidad(s.salen)))
	}

	resto := Redondear(producto.Stock-s.salen, 3)
	if resto < tolerancia {
		resto = 0
	}
	producto.Stock = resto

	costo := producto.CostoPromedio
	if s.costo != nil {
		costo = *s.costo
	}
	ganancia := Redondear(s.importe-s.salen*costo, 2)

	return Resultado{
		Producto: producto, Presentacion: s.presentacion, Cantidad: s.cantidad, UnidadesBase: s.salen,
		Importe: s.importe, StockResultante: producto.Stock, CostoPromedio: producto.CostoPromedio,
		Ganancia: &ganancia, Suelto: s.suelto, Regla: s.regla, UnidadSunat: s.unidadSunat,
		PresentacionID: s.presentacionID, TipoIgv: s.tipoIgv, Descuento: s.descuento, Regalo: s.regalo,
	}, nil
}

// Precio propio de la fracción (¼ kg) o, si no lo tiene, proporcional al kilo.
// Redondear baja a los diez céntimos, a favor del cliente.
func cobrar(producto *models.Producto, suelta *models.Presentacion, unidades float64, redondear bool) (float64, string) {
	for _, p := range producto.Presentaciones {
		if p.SeVende && p.Factor < 1 && p.PrecioVenta > 0 && math.Abs(p.Factor-unidades) < tolerancia {
			return p.PrecioVenta, "precio de " + p.Nombre
		}
	}

	exacto := Redondear(unidades*suelta.PrecioVenta, 2)
	if !redondear {
		return exacto, "proporcional"
	}
	abajo := math.Floor(exacto*10+0.000001) / 10
	if math.Abs(abajo-exacto) < 0.001 {
		return abajo, "proporcional"
	}

	return abajo, "redondeado a favor del cliente"
}

// "12", "12.5", "0.125": hasta tres decimales, sin ceros de más.
func cantidad(v float64) string {
	texto := strconv.FormatFloat(v, 'f', 3, 64)

	return strings.TrimSuffix(strings.TrimRight(texto, "0"), ".")
}

// Soles escribe un importe como 1,234.50.
func Soles(v float64) string {
	texto := strconv.FormatFloat(math.Abs(v), 'f', 2, 64)
	entero, decimal, _ := strings.Cut(texto, ".")
	for i := len(entero) - 3; i > 0; i -= 3 {
		entero = entero[:i] + "," + entero[i:]
	}
	if v < 0 {
		entero = "-" + entero
	}

	return entero + "." + decimal
}

// Comprar suma al stock y promedia el costo.
func Comprar(producto *models.Producto, p models.Presentacion, cantidad, total float64) (Resultado, error) {
	var vacio Resultado
	if p.Factor < 0.9995 {
		return vacio, Error("\"" + p.Nombre + "\" es solo para vender.")
	}
	if err := validarCantidad(producto, p, cantidad); err != nil {
		return vacio, err
	}
	if total <= 0 {
		return vacio, Error("Escribe cuánto pagaste.")
	}

	entran := Redondear(cantidad*p.Factor, 3)
	stock := Redondear(producto.Stock+entran, 3)
	anterior := producto.Stock * producto.CostoPromedio
	producto.CostoPromedio = Redondear((anterior+total)/stock, 6)
	producto.Stock = stock

	return Resultado{
		Producto: producto, Presentacion: p.Nombre, Cantidad: cantidad, UnidadesBase: entran,
		Importe: Redondear(total, 2), StockResultante: stock, CostoPromedio: producto.CostoPromedio,
		UnidadSunat: p.CodigoSunat, PresentacionID: &p.ID,
	}, nil
}

// Retirar deshace una compra: saca lo que entró y lo que costó.
func Retirar(producto *models.Producto, unidades, pagado float64) error {
	if unidades > producto.Stock+0.0005 {
		return Error("Ya salió parte de lo comprado: no alcanza el stock para anularlo.")
	}
	stock := Redondear(producto.Stock-unidades, 3)
	if stock < 0.0005 {
		producto.Stock = 0

		return nil
	}
	// Si las cuentas no dan (hubo ventas de por medio), se queda el promedio.
	if valor := producto.Stock*producto.CostoPromedio - pagado; valor > 0 {
		producto.CostoPromedio = Redondear(valor/stock, 6)
	}
	producto.Stock = stock

	return nil
}

// Recortar deja el texto en n letras como mucho.
func Recortar(texto string, n int) string {
	if letras := []rune(texto); len(letras) > n {
		return string(letras[:n])
	}

	return texto
}
