package ventas

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"go.laravel.com/date"
	"math"
	"slices"
	"strings"

	"go.laravel.com/db"
	"go.laravel.com/model"

	"app/acceso"
	"app/avisos"
	"app/caja"
	"app/comprobantes"
	"app/contactos"
	"app/credito"
	"app/falla"
	"app/inquilino"
	"app/inventario"
	"app/mediospago"
	"app/models"
)

// Pago es cómo se paga y a quién queda anotada la venta.
type Pago struct {
	MedioPagoID int64
	Recibido    *float64
	Cliente     string
	ClienteID   *int64
	// Del comprobante, si se pidió: con eso también se reconoce al cliente.
	Documento, Direccion string
}

// Nueva es una venta por cobrar.
type Nueva struct {
	Lineas      []Linea
	Descuento   *inventario.Descuento
	Pago        Pago
	Referencia  string
	Comprobante *comprobantes.DeVenta
}

// Correccion es cómo debe quedar una venta ya cobrada.
type Correccion struct {
	Lineas     []Linea
	Pago       Pago
	Referencia string
	// Para ventas de otro turno: si la diferencia en efectivo se mueve ahora.
	MoverCaja bool
}

// Cotizacion es lo que se cobraría, antes de confirmar.
type Cotizacion struct {
	Totales
	Lineas []inventario.Resultado
	// Solo al corregir.
	DelTurno bool
}

// Cotizar calcula sin guardar nada.
func Cotizar(ctx context.Context, usuario *models.User, lineas []Linea, global *inventario.Descuento) (*Cotizacion, error) {
	resultados, _, err := calcular(ctx, usuario, lineas, global, false)
	if err != nil {
		return nil, err
	}
	totales := sumar(resultados)

	return &Cotizacion{Totales: totales, Lineas: resultados}, exigirCobro(totales)
}

func calcular(ctx context.Context, usuario *models.User, lineas []Linea, global *inventario.Descuento, bloquear bool) ([]inventario.Resultado, productos, error) {
	posiciones := make([]int, len(lineas))
	for i := range lineas {
		posiciones[i] = i
	}
	resultados, tocados, err := procesar(ctx, usuario, lineas, posiciones, bloquear, nil)
	if err != nil || global == nil {
		return resultados, tocados, err
	}

	return resultados, tocados, repartir(ctx, usuario, resultados, *global)
}

// Registrar cobra. Devuelve false si la app reintentó y la venta ya estaba.
func Registrar(ctx context.Context, usuario *models.User, nueva Nueva) (int64, bool, error) {
	if id, err := yaRegistrada(ctx, usuario, nueva.Referencia); err != nil || id != 0 {
		return id, false, err
	}

	if nueva.Comprobante != nil {
		puede, err := acceso.Puede(ctx, usuario, "comprobantes.emitir")
		if err != nil {
			return 0, false, err
		}
		if !puede {
			return 0, false, falla.Campo("comprobante", "No tienes permiso para emitir boletas ni facturas.")
		}

	}
	var emitido *models.Comprobante
	var vendidos productos
	if c := nueva.Comprobante; c != nil {
		// El cliente de la boleta o factura es el de la venta.
		if strings.TrimSpace(nueva.Pago.Cliente) == "" {
			nueva.Pago.Cliente = c.Cliente.Nombre
		}
		nueva.Pago.Documento, nueva.Pago.Direccion = c.Cliente.NumDoc, c.Cliente.Direccion
	}

	id, err := db.TransactionValueWithAttempts(ctx, 3, func(ctx context.Context) (int64, error) {
		resultados, tocados, err := calcular(ctx, usuario, nueva.Lineas, nueva.Descuento, true)
		if err != nil {
			return 0, err
		}
		totales := sumar(resultados)
		if err := exigirCobro(totales); err != nil {
			return 0, err
		}
		// El pago se revisa antes de guardar: si no alcanza, no cambia nada.
		datos, err := pago(ctx, usuario, nueva.Pago, totales.Total, nil)
		if err != nil {
			return 0, err
		}
		if err := guardarStock(ctx, tocados, idsDe(resultados)); err != nil {
			return 0, err
		}
		vendidos = tocados
		fecha := date.Now(ctx)

		// Toma el turno de la bodega antes de mirar la caja.
		numero, err := siguienteNumero(ctx, *usuario.EmpresaID)
		if err != nil {
			return 0, err
		}
		// Con la caja cerrada se vende igual, sin turno.
		abierta, err := caja.Abierta(ctx, *usuario.EmpresaID, true)
		if err != nil {
			return 0, err
		}

		venta := models.Venta{
			EmpresaID: *usuario.EmpresaID, UsuarioID: &usuario.ID, Numero: numero, Fecha: fecha,
			Total: totales.Total, Ganancia: totales.Ganancia,
		}
		datos.aplicar(&venta)
		if abierta != nil {
			venta.CajaID = &abierta.ID
		}
		if nueva.Referencia != "" {
			venta.ReferenciaExterna = &nueva.Referencia
		}
		if err := model.Create(ctx, &venta); err != nil {
			return 0, err
		}
		if err := crearLineas(ctx, movimientos(resultados, models.Movimiento{
			EmpresaID: venta.EmpresaID, UsuarioID: &usuario.ID, VentaID: &venta.ID,
			Tipo: models.MovVenta, Fecha: fecha,
		})); err != nil {
			return 0, err
		}

		if venta.MedioPagoTipo == models.Credito {
			if err := credito.ExigirLinea(ctx, *venta.ClienteID); err != nil {
				return 0, err
			}
			if err := credito.Aplicar(ctx, usuario, *venta.ClienteID); err != nil {
				return 0, err
			}
		}

		// Si no se puede emitir, la venta tampoco se guarda.
		emitido = nil
		if nueva.Comprobante != nil {
			emitido, err = comprobantes.RegistrarDeVenta(ctx, usuario, &venta, *nueva.Comprobante)
			if err != nil {
				return 0, err
			}
		}

		return venta.ID, nil
	})
	// Dos reintentos a la vez con la misma referencia: gana el primero.
	if db.IsUniqueViolation(err) {
		if anterior, otro := yaRegistrada(ctx, usuario, nueva.Referencia); otro != nil || anterior != 0 {
			return anterior, false, otro
		}
	}

	if err == nil {
		avisos.StockDe(ctx, *usuario.EmpresaID, vendidos)
	}
	// SUNAT se llama con todo guardado, sin mantener bloqueos abiertos.
	if err == nil && emitido != nil {
		comprobantes.IntentarEnvio(ctx, emitido.ID)
	}

	return id, err == nil, err
}

// Anular devuelve el stock y el dinero.
func Anular(ctx context.Context, usuario *models.User, id int64, motivo string) error {
	var nota *int64
	var devueltos productos
	err := db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		venta, err := bloquear(ctx, id)
		if err != nil {
			return err
		}
		if venta.AnuladaEl != nil {
			// Anulada antes de que saliera la nota: se saca ahora.
			nota, err = comprobantes.RegistrarAnulacion(ctx, usuario, venta, motivo)

			return err
		}

		// Ya se cobró algo de lo fiado. Lo tomado de un anticipo vuelve solo.
		cobrado, err := inquilino.Consulta[models.Abono](ctx).
			WhereEq("venta_id", id).WhereNull("anulado_el").WhereEq("de_anticipo", false).Exists(ctx)
		if err != nil {
			return err
		}
		if cobrado {
			return falla.Campo("venta", "Tiene cobros registrados: anúlalos primero en Cuentas por cobrar.")
		}
		if err := credito.Liberar(ctx, usuario, venta); err != nil {
			return err
		}

		// Mismo orden de reservas que al vender: productos y luego caja.
		devueltos, err = devolverStock(ctx, usuario, venta, motivo)
		if err != nil {
			return err
		}
		sale, err := caja.DevolverVenta(ctx, usuario, venta)
		if err != nil {
			return err
		}
		if sale {
			venta.CajaID = nil
		}
		nota, err = comprobantes.RegistrarAnulacion(ctx, usuario, venta, motivo)
		if err != nil {
			return err
		}
		ahora := date.Now(ctx)
		venta.AnuladaEl, venta.AnuladaPor, venta.MotivoAnulacion = &ahora, &usuario.ID, &motivo
		if err := model.Save(ctx, venta); err != nil {
			return err
		}

		if venta.MedioPagoTipo == models.Credito && venta.ClienteID != nil {
			return credito.Aplicar(ctx, usuario, *venta.ClienteID)
		}

		return nil
	})
	if err == nil && nota != nil {
		comprobantes.IntentarEnvio(ctx, *nota)
	}
	if err == nil {
		avisos.StockDe(ctx, *usuario.EmpresaID, devueltos)
	}

	return err
}

// CotizarCorreccion muestra cómo quedaría antes de guardarla.
func CotizarCorreccion(ctx context.Context, usuario *models.User, venta *models.Venta, lineas []Linea) (*Cotizacion, error) {
	if err := exigirCorregible(ctx, venta); err != nil {
		return nil, err
	}
	plan, err := armar(ctx, usuario, venta, lineas, false)
	if err != nil {
		return nil, err
	}
	totales := sumar(plan.lineas)
	if err := exigirCobro(totales); err != nil {
		return nil, err
	}
	delTurno, err := caja.EsDelTurno(ctx, usuario, venta)

	return &Cotizacion{Totales: totales, Lineas: plan.lineas, DelTurno: delTurno}, err
}

// Editar corrige una venta ya cobrada.
func Editar(ctx context.Context, usuario *models.User, id int64, c Correccion) error {
	var corregidos productos
	err := db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		venta, err := bloquear(ctx, id)
		if err != nil {
			return err
		}
		// Un reintento de la app no corrige dos veces.
		if c.Referencia != "" {
			hecha, err := inquilino.Consulta[models.VentaCambio](ctx).
				WhereEq("venta_id", id).WhereEq("referencia_externa", c.Referencia).Exists(ctx)
			if err != nil || hecha {
				return err
			}
		}

		if err := exigirCorregible(ctx, venta); err != nil {
			return err
		}
		plan, err := armar(ctx, usuario, venta, c.Lineas, true)
		if err != nil {
			return err
		}
		totales := sumar(plan.lineas)
		if err := exigirCobro(totales); err != nil {
			return err
		}
		datos, err := pago(ctx, usuario, c.Pago, totales.Total, venta)
		if err != nil {
			return err
		}
		if err := exigirCobrosCompatibles(ctx, venta, datos, totales.Total); err != nil {
			return err
		}
		if len(plan.quitadas) == 0 && len(plan.nuevas) == 0 && datos.igualQue(venta) {
			return nil
		}

		// La caja va antes de cambiar la venta: así conserva lo que tenía.
		efectivo := 0.0
		if datos.medio.Tipo == models.Efectivo {
			efectivo = totales.Total
		}
		if err := caja.CorregirVenta(ctx, usuario, venta, efectivo, c.MoverCaja); err != nil {
			return err
		}
		antes, err := foto(ctx, venta)
		if err != nil {
			return err
		}
		ahora := date.Now(ctx)
		// Si debe más que antes, hay que volver a mirar su línea.
		debeMas := venta.MedioPagoTipo != models.Credito || !mismoID(venta.ClienteID, datos.clienteID) ||
			totales.Total > venta.Total+0.001
		if err := credito.Liberar(ctx, usuario, venta); err != nil {
			return err
		}
		var anterior *int64
		if venta.MedioPagoTipo == models.Credito {
			anterior = venta.ClienteID
		}

		if err := guardarStock(ctx, plan.productos, plan.tocados); err != nil {
			return err
		}
		corregidos = plan.productos
		if len(plan.quitadas) > 0 {
			if _, err := inquilino.Consulta[models.Movimiento](ctx).WhereIn("id", plan.quitadas).
				Update(ctx, db.Values{"reemplazado_el": ahora}); err != nil {
				return err
			}
		}
		if err := crearLineas(ctx, plan.vueltas); err != nil {
			return err
		}
		if err := crearLineas(ctx, movimientos(plan.nuevas, models.Movimiento{
			EmpresaID: venta.EmpresaID, UsuarioID: &usuario.ID, VentaID: &venta.ID,
			Tipo: models.MovVenta, Fecha: ahora,
		})); err != nil {
			return err
		}

		datos.aplicar(venta)
		venta.Total, venta.Ganancia = totales.Total, totales.Ganancia
		if err := model.Save(ctx, venta); err != nil {
			return err
		}
		cambio := models.VentaCambio{
			EmpresaID: venta.EmpresaID, VentaID: venta.ID, UsuarioID: &usuario.ID,
			Antes: db.JSON[models.Foto]{V: antes}, Fecha: ahora,
		}
		if c.Referencia != "" {
			cambio.ReferenciaExterna = &c.Referencia
		}
		if err := model.Create(ctx, &cambio); err != nil {
			return err
		}

		if datos.medio.Tipo == models.Credito {
			if debeMas {
				if err := credito.ExigirLinea(ctx, *datos.clienteID); err != nil {
					return err
				}
			}
			if err := credito.Aplicar(ctx, usuario, *datos.clienteID); err != nil {
				return err
			}
		}
		// Si la venta cambió de dueño, lo suyo paga lo demás que deba.
		if anterior != nil && !mismoID(anterior, datos.clienteID) {
			return credito.Aplicar(ctx, usuario, *anterior)
		}

		return nil
	})
	if err == nil {
		avisos.StockDe(ctx, *usuario.EmpresaID, corregidos)
	}

	return err
}

// Cómo quedaría la venta. Las líneas que siguen igual no se tocan; las quitadas
// o cambiadas vuelven al stock y las cambiadas y nuevas salen.
type plan struct {
	lineas    []inventario.Resultado
	nuevas    []inventario.Resultado
	quitadas  []int64
	vueltas   []models.Movimiento
	productos productos
	tocados   []int64
}

func armar(ctx context.Context, usuario *models.User, venta *models.Venta, lineas []Linea, bloquearFilas bool) (*plan, error) {
	actuales, err := lineasDe(ctx, venta.ID)
	if err != nil {
		return nil, err
	}
	pendientes := map[int64]models.Movimiento{}
	for _, linea := range actuales {
		pendientes[linea.ID] = linea
	}

	type cambio struct {
		original         models.Movimiento
		cantidad, precio float64
	}
	iguales := map[int]models.Movimiento{}
	cambiadas := map[int]cambio{}
	var nuevas []Linea
	var posNuevas, posCambiadas []int

	for i, linea := range lineas {
		if linea.LineaID == nil {
			nuevas, posNuevas = append(nuevas, linea), append(posNuevas, i)
			continue
		}
		original, hay := pendientes[*linea.LineaID]
		if !hay {
			return nil, falla.Campo(posicion(i), "Esa venta cambió: ciérrala y vuelve a abrirla.")
		}
		delete(pendientes, *linea.LineaID)

		cobrado := original.Importe / original.Cantidad
		cantidad, precio := original.Cantidad, cobrado
		if linea.Cantidad != nil {
			cantidad = *linea.Cantidad
		}
		if linea.Precio != nil {
			precio = *linea.Precio
		}
		switch {
		case math.Abs(cantidad-original.Cantidad) < 0.0005 && math.Abs(precio-cobrado) < 0.001:
			iguales[i] = original
		case original.Suelto:
			return nil, falla.Campo(posicion(i), "Lo suelto no se cambia: quítalo y vuelve a pesarlo.")
		default:
			cambiadas[i] = cambio{original, cantidad, precio}
			posCambiadas = append(posCambiadas, i)
		}
	}

	// Vuelve todo lo que ya no queda igual: lo quitado y lo cambiado.
	var vuelven []models.Movimiento
	for _, i := range posCambiadas {
		vuelven = append(vuelven, cambiadas[i].original)
	}
	for _, linea := range actuales {
		if _, quitada := pendientes[linea.ID]; quitada {
			vuelven = append(vuelven, linea)
		}
	}

	todos := productos{}
	ids := make([]int64, 0, len(vuelven)+len(iguales))
	for _, linea := range vuelven {
		ids = append(ids, linea.ProductoID)
	}
	for _, linea := range iguales {
		ids = append(ids, linea.ProductoID)
	}
	if err := cargar(ctx, todos, ids, bloquearFilas); err != nil {
		return nil, err
	}
	vueltas := devolver(ctx, usuario, vuelven, todos, models.MovCorreccionVenta, "Venta corregida")

	resultados := map[int]inventario.Resultado{}
	for _, i := range posCambiadas {
		c := cambiadas[i]
		producto := todos[c.original.ProductoID]
		if err := exigirPrecio(ctx, usuario, producto, c.original, c.precio); err != nil {
			return nil, err
		}
		r, err := inventario.Recontar(producto, c.original, c.cantidad, c.precio)
		if motivo, ok := errors.AsType[inventario.Error](err); ok {
			return nil, falla.Campo(posicion(i), producto.Nombre+": "+motivo.Error())
		}
		if err != nil {
			return nil, err
		}
		resultados[i] = r
	}

	if len(nuevas) > 0 {
		calculadas, tocados, err := procesar(ctx, usuario, nuevas, posNuevas, bloquearFilas, todos)
		if err != nil {
			return nil, err
		}
		todos = tocados
		for n, i := range posNuevas {
			resultados[i] = calculadas[n]
		}
	}

	p := &plan{productos: todos, vueltas: vueltas}
	for i := range lineas {
		if r, sale := resultados[i]; sale {
			p.nuevas = append(p.nuevas, r)
			p.lineas = append(p.lineas, r)
		} else if original, igual := iguales[i]; igual {
			p.lineas = append(p.lineas, comoEstaba(todos[original.ProductoID], original))
		}
	}
	for _, linea := range vuelven {
		p.quitadas = append(p.quitadas, linea.ID)
		p.tocados = append(p.tocados, linea.ProductoID)
	}
	p.tocados = append(p.tocados, idsDe(p.nuevas)...)

	return p, nil
}

// Una línea que no cambia, tal como se cobró.
func comoEstaba(producto *models.Producto, linea models.Movimiento) inventario.Resultado {
	return inventario.Resultado{
		Producto: producto, Presentacion: linea.PresentacionNombre, Cantidad: linea.Cantidad,
		UnidadesBase: linea.UnidadesBase, Importe: linea.Importe, StockResultante: producto.Stock,
		CostoPromedio: producto.CostoPromedio, Ganancia: linea.Ganancia, Suelto: linea.Suelto,
		Descuento: linea.Descuento, Regalo: linea.Regalo,
	}
}

// Lo vendido vuelve al almacén, al costo que tenía al venderse. Cambia el stock
// en memoria y arma las filas del kárdex.
func devolver(ctx context.Context, usuario *models.User, lineas []models.Movimiento, todos productos, tipo, motivo string) []models.Movimiento {
	filas := make([]models.Movimiento, 0, len(lineas))
	for _, linea := range lineas {
		producto := todos[linea.ProductoID]
		inventario.Devolver(producto, linea.UnidadesBase, inventario.CostoVendido(linea))
		filas = append(filas, models.Movimiento{
			EmpresaID: linea.EmpresaID, ProductoID: linea.ProductoID, PresentacionID: linea.PresentacionID,
			VentaID: linea.VentaID, ProductoNombre: linea.ProductoNombre,
			PresentacionNombre: linea.PresentacionNombre, CodigoSunat: linea.CodigoSunat,
			TipoIgv: linea.TipoIgv, Cantidad: linea.Cantidad, UnidadesBase: linea.UnidadesBase,
			Importe: linea.Importe, Suelto: linea.Suelto, UsuarioID: &usuario.ID, Tipo: tipo,
			Fecha: date.Now(ctx), StockResultante: producto.Stock, Motivo: &motivo,
		})
	}

	return filas
}

func devolverStock(ctx context.Context, usuario *models.User, venta *models.Venta, motivo string) (productos, error) {
	lineas, err := lineasDe(ctx, venta.ID)
	if err != nil {
		return nil, err
	}
	todos := productos{}
	ids := make([]int64, len(lineas))
	for i, linea := range lineas {
		ids[i] = linea.ProductoID
	}
	if err := cargar(ctx, todos, ids, true); err != nil {
		return nil, err
	}
	filas := devolver(ctx, usuario, lineas, todos, models.MovAnulacionVenta, motivo)
	if err := guardarStock(ctx, todos, todos.ids()); err != nil {
		return nil, err
	}

	return todos, crearLineas(ctx, filas)
}

func exigirPrecio(ctx context.Context, usuario *models.User, producto *models.Producto, linea models.Movimiento, precio float64) error {
	// Dejar el cobrado o volver al de lista lo puede cualquiera que corrija.
	if math.Abs(precio-linea.Importe/linea.Cantidad) < 0.001 {
		return nil
	}
	if linea.PresentacionID != nil {
		if p := presentacionDe(producto, *linea.PresentacionID); p != nil && math.Abs(precio-p.PrecioVenta) < 0.001 {
			return nil
		}
	}
	puede, err := acceso.Puede(ctx, usuario, "ventas.rebajar")
	if err == nil && !puede {
		return falla.Campo("precio", "No tienes permiso para cambiar el precio.")
	}

	return err
}

func exigirCorregible(ctx context.Context, venta *models.Venta) error {
	if venta.AnuladaEl != nil {
		return falla.Campo("venta", "La venta está anulada.")
	}

	return sinComprobante(ctx, venta.ID)
}

// Una rechazada por SUNAT no vale: esa venta sigue siendo nota de venta.
func sinComprobante(ctx context.Context, venta int64) error {
	c, err := inquilino.Consulta[models.Comprobante](ctx).
		Select("id", "serie", "numero").WhereEq("venta_id", venta).Where("estado", "<>", "rechazado").
		OrderByDesc("id").First[models.Comprobante](ctx)
	if errors.Is(err, sql.ErrNoRows) {
		return nil
	}
	if err != nil {
		return err
	}
	return falla.Campo("venta", "Tiene "+NumeroComprobante(c)+
		": una boleta o factura no se cambia. Anúlala y vuelve a cobrar.")
}

// Datos del pago ya revisados.
type pagado struct {
	medio     *models.MedioPago
	recibido  *float64
	vuelto    float64
	cliente   *string
	clienteID *int64
}

func (p pagado) aplicar(venta *models.Venta) {
	venta.MedioPagoID, venta.MedioPagoNombre, venta.MedioPagoTipo = &p.medio.ID, p.medio.Nombre, p.medio.Tipo
	venta.Recibido, venta.Vuelto = p.recibido, p.vuelto
	venta.Cliente, venta.ClienteID = p.cliente, p.clienteID
}

func (p pagado) igualQue(venta *models.Venta) bool {
	recibido := func(v *float64) float64 {
		if v == nil {
			return 0
		}

		return *v
	}
	mismoCliente := (venta.Cliente == nil) == (p.cliente == nil) &&
		(p.cliente == nil || *venta.Cliente == *p.cliente)

	return venta.MedioPagoID != nil && *venta.MedioPagoID == p.medio.ID &&
		mismoID(venta.ClienteID, p.clienteID) && mismoCliente &&
		math.Abs(recibido(venta.Recibido)-recibido(p.recibido)) < 0.001
}

// Revisa que el pago cubra el total y arma lo que se guarda de él.
func pago(ctx context.Context, usuario *models.User, datos Pago, total float64, anterior *models.Venta) (pagado, error) {
	var p pagado
	medio, err := mediospago.ParaCobrar(ctx, usuario, datos.MedioPagoID)
	if err != nil {
		return p, err
	}
	p.medio = medio

	if medio.Tipo == models.Efectivo {
		recibido := 0.0
		if datos.Recibido != nil {
			recibido = inventario.Redondear(*datos.Recibido, 2)
		}
		if recibido < total-0.001 {
			return p, falla.Campo("recibido", "Faltan S/ "+inventario.Soles(total-recibido)+".")
		}
		p.recibido, p.vuelto = &recibido, inventario.Redondear(recibido-total, 2)
	}

	fiado := medio.Tipo == models.Credito
	nombre := strings.TrimSpace(datos.Cliente)
	var quien *string
	// Al corregir sin tocar al cliente, sigue el que estaba.
	seguir := anterior != nil && anterior.ClienteID != nil && datos.ClienteID == nil && nombre == ""
	switch {
	case seguir:
		quien, p.clienteID = anterior.Cliente, anterior.ClienteID
	case datos.ClienteID != nil:
		contacto, err := contactos.Exigir(ctx, models.Cliente, *datos.ClienteID, "cliente_id")
		if err != nil {
			return p, err
		}
		quien, p.clienteID = &contacto.Nombre, &contacto.ID
	case nombre != "" && (fiado || datos.Documento != ""):
		contacto, err := contactos.Reconocer(ctx, usuario, models.Cliente, nombre, datos.Documento, datos.Direccion)
		if err != nil {
			return p, err
		}
		quien, p.clienteID = &contacto.Nombre, &contacto.ID
	}

	// El nombre en la venta solo se guarda para lo fiado.
	if fiado {
		if quien == nil {
			return p, falla.Campo("cliente", "Escribe quién se lleva fiado.")
		}
		p.cliente = quien
	}

	return p, nil
}

func exigirCobrosCompatibles(ctx context.Context, venta *models.Venta, datos pagado, total float64) error {
	abonos, err := inquilino.Consulta[models.Abono](ctx).
		WhereEq("venta_id", venta.ID).WhereNull("anulado_el").WhereEq("de_anticipo", false).Get(ctx)
	if err != nil {
		return err
	}
	cobrado := 0.0
	for _, abono := range abonos {
		cobrado += abono.Monto
	}
	cobrado = inventario.Redondear(cobrado, 2)
	if cobrado <= 0 {
		return nil
	}

	if datos.medio.Tipo != models.Credito || !mismoID(datos.clienteID, venta.ClienteID) || total < cobrado-0.001 {
		return falla.Campo("venta", "Ya se cobraron S/ "+inventario.Soles(cobrado)+" de esta venta: debe seguir fiada "+
			"al mismo cliente y no bajar de ese monto. Corrige primero los cobros en Cuentas por cobrar.")
	}

	return nil
}

// Cómo estaba la venta antes de corregirla.
func foto(ctx context.Context, venta *models.Venta) (models.Foto, error) {
	lineas, err := lineasDe(ctx, venta.ID)
	f := models.Foto{Total: venta.Total, MedioPago: venta.MedioPagoNombre, Cliente: venta.Cliente}
	for _, l := range lineas {
		f.Lineas = append(f.Lineas, models.FotoLinea{
			ProductoNombre: l.ProductoNombre, PresentacionNombre: l.PresentacionNombre,
			Cantidad: l.Cantidad, Importe: l.Importe,
		})
	}

	return f, err
}

func lineasDe(ctx context.Context, venta int64) ([]models.Movimiento, error) {
	return inquilino.Consulta[models.Movimiento](ctx).WhereEq("venta_id", venta).
		WhereEq("tipo", models.MovVenta).WhereNull("reemplazado_el").OrderBy("id").Get(ctx)
}

func crearLineas(ctx context.Context, filas []models.Movimiento) error {
	for i := range filas {
		if err := model.Create(ctx, &filas[i]); err != nil {
			return err
		}
	}

	return nil
}

func guardarStock(ctx context.Context, todos productos, ids []int64) error {
	hechos := []int64{}
	for _, id := range ids {
		if slices.Contains(hechos, id) {
			continue
		}
		hechos = append(hechos, id)
		p := todos[id]
		if _, err := inquilino.Consulta[models.Producto](ctx).WhereEq("id", id).
			Update(ctx, db.Values{"stock": p.Stock, "costo_promedio": p.CostoPromedio}); err != nil {
			return err
		}
	}

	return nil
}

func idsDe(resultados []inventario.Resultado) []int64 {
	ids := make([]int64, len(resultados))
	for i, r := range resultados {
		ids[i] = r.Producto.ID
	}

	return ids
}

func siguienteNumero(ctx context.Context, empresa int64) (int64, error) {
	// La fila de la empresa hace de turno: dos cajas no toman el mismo número.
	if err := caja.Reservar(ctx, empresa); err != nil {
		return 0, err
	}
	// Lectura con bloqueo para ver también lo que otra caja acaba de guardar.
	ultima, err := inquilino.Consulta[models.Venta](ctx).WhereEq("empresa_id", empresa).
		OrderByDesc("numero").LockForUpdate().First(ctx)
	if errors.Is(err, sql.ErrNoRows) {
		return 1, nil
	}

	return ultima.Numero + 1, err
}

func bloquear(ctx context.Context, id int64) (*models.Venta, error) {
	venta, err := inquilino.Consulta[models.Venta](ctx).LockForUpdate().Find(ctx, id)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, falla.NoEncontrado()
	}

	return &venta, err
}

func yaRegistrada(ctx context.Context, usuario *models.User, referencia string) (int64, error) {
	if referencia == "" {
		return 0, nil
	}
	venta, err := inquilino.Consulta[models.Venta](ctx).
		WhereEq("empresa_id", *usuario.EmpresaID).WhereEq("referencia_externa", referencia).First(ctx)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}

	return venta.ID, err
}

func mismoID(a, b *int64) bool {
	if a == nil || b == nil {
		return a == b
	}

	return *a == *b
}

func posicion(i int) string { return fmt.Sprintf("lineas.%d", i) }

// NumeroComprobante es como se lee en la boleta o factura.
func NumeroComprobante(c models.Comprobante) string {
	return fmt.Sprintf("%s-%d", c.Serie, c.Numero)
}
