// Package compras registra lo que la bodega compra: cuándo llega, cómo se paga
// y lo que se le devuelve al proveedor.
package compras

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"math"
	"slices"
	"strconv"
	"strings"

	"go.laravel.com/date"
	"go.laravel.com/db"
	"go.laravel.com/model"

	"app/avisos"
	"app/caja"
	"app/contactos"
	"app/falla"
	"app/inquilino"
	"app/inventario"
	"app/mediospago"
	"app/models"
	"app/respuesta"
)

// Linea es lo que se compra: cuesta CostoTotal o CostoUnitario cada uno.
type Linea struct {
	PresentacionID            int64
	Cantidad                  float64
	CostoUnitario, CostoTotal *float64
}

// Pago es con qué se paga; sin Monto, la compra entera.
type Pago struct {
	MedioPagoID int64
	Monto       *float64
}

type Nueva struct {
	Referencia  string
	ProveedorID *int64
	Credito     bool
	Vence       *date.Date
	DeCaja      bool
	Pagos       []Pago
	PorRecibir  bool
	Lineas      []Linea
}

// Cotizacion es lo que entraría si se registrara.
type Cotizacion struct {
	Lineas []inventario.Resultado
	Total  float64
}

// Llegada es cuánto llegó de la línea Indice de lo que faltaba.
type Llegada struct {
	Indice   int
	Cantidad float64
}

// Reembolso es con qué devolvió el proveedor y si fue a la caja.
type Reembolso struct {
	MedioPagoID int64
	ACaja       bool
}

type productos map[int64]*models.Producto

func cargar(ctx context.Context, ids []int64, bloquear bool) (productos, error) {
	todos := productos{}
	if len(ids) == 0 {
		return todos, nil
	}
	consulta := inquilino.Consulta[models.Producto](ctx).WhereIn("id", ids).OrderBy("id")
	if bloquear {
		consulta = consulta.LockForUpdate()
	}
	lista, err := consulta.With("presentaciones").Get(ctx)
	for i := range lista {
		todos[lista[i].ID] = &lista[i]
	}

	return todos, err
}

func guardar(ctx context.Context, todos productos) error {
	ids := make([]int64, 0, len(todos))
	for id := range todos {
		ids = append(ids, id)
	}
	slices.Sort(ids)
	for _, id := range ids {
		if _, err := inquilino.Consulta[models.Producto](ctx).WhereEq("id", id).
			Update(ctx, db.Values{"stock": todos[id].Stock, "costo_promedio": todos[id].CostoPromedio}); err != nil {
			return err
		}
	}

	return nil
}

// Suma las líneas al stock en memoria. Es todo o nada.
func calcular(ctx context.Context, lineas []Linea, bloquear bool) ([]inventario.Resultado, productos, error) {
	productoDe := make([]int64, len(lineas))
	for i, linea := range lineas {
		p, err := inquilino.Consulta[models.Presentacion](ctx).Find(ctx, linea.PresentacionID)
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, falla.Campo(fmt.Sprintf("lineas.%d.presentacion_id", i), "Esa presentación no existe.")
		}
		if err != nil {
			return nil, nil, err
		}
		productoDe[i] = p.ProductoID
	}

	todos, err := cargar(ctx, productoDe, bloquear)
	if err != nil {
		return nil, nil, err
	}

	resultados := make([]inventario.Resultado, 0, len(lineas))
	for i, linea := range lineas {
		campo := fmt.Sprintf("lineas.%d", i)
		producto := todos[productoDe[i]]
		if producto == nil {
			return nil, nil, falla.Campo(campo+".producto_id", "Ese producto no existe.")
		}
		if !producto.Activo {
			return nil, nil, falla.Campo(campo, producto.Nombre+" fue eliminado.")
		}
		var presentacion models.Presentacion
		for _, p := range producto.Presentaciones {
			if p.ID == linea.PresentacionID {
				presentacion = p
			}
		}
		total := 0.0
		if linea.CostoTotal != nil {
			total = *linea.CostoTotal
		} else if linea.CostoUnitario != nil {
			total = inventario.Redondear(linea.Cantidad**linea.CostoUnitario, 2)
		}

		resultado, err := inventario.Comprar(producto, presentacion, linea.Cantidad, total)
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

func sumar(resultados []inventario.Resultado) float64 {
	total := 0.0
	for _, r := range resultados {
		total += r.Importe
	}

	return inventario.Redondear(total, 2)
}

// Cotizar calcula una compra sin guardarla.
func Cotizar(ctx context.Context, lineas []Linea) (*Cotizacion, error) {
	resultados, _, err := calcular(ctx, lineas, false)
	if err != nil {
		return nil, err
	}

	return &Cotizacion{Lineas: resultados, Total: sumar(resultados)}, nil
}

func yaRegistrada(ctx context.Context, usuario *models.User, referencia string) (int64, error) {
	if referencia == "" {
		return 0, nil
	}
	compra, err := inquilino.Consulta[models.Compra](ctx).WhereEq("empresa_id", *usuario.EmpresaID).
		WhereEq("referencia_externa", referencia).First(ctx)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}

	return compra.ID, err
}

type metodo struct {
	medio *models.MedioPago
	monto *float64
}

func metodos(ctx context.Context, usuario *models.User, pagos []Pago) ([]metodo, error) {
	lista := make([]metodo, 0, len(pagos))
	for _, pago := range pagos {
		medio, err := mediospago.ParaCobrar(ctx, usuario, pago.MedioPagoID)
		if err != nil {
			return nil, err
		}
		if medio.Tipo == models.Credito {
			return nil, falla.Campo("medio_pago_id", "Elige con qué pagaste. Si la debes, ponla al crédito.")
		}
		m := metodo{medio: medio}
		if pago.Monto != nil {
			monto := inventario.Redondear(*pago.Monto, 2)
			m.monto = &monto
		}
		lista = append(lista, m)
	}

	return lista, nil
}

// Cuánto se paga con cada método. Al contado deben sumar la compra; al crédito,
// menos: la diferencia es la deuda.
func repartir(pagos []metodo, total float64, credito bool) ([]models.PagoDeCompra, float64, error) {
	var pagados []models.PagoDeCompra
	suma := 0.0
	for _, p := range pagos {
		monto := total
		if p.monto != nil {
			monto = *p.monto
		}
		pagados = append(pagados, models.PagoDeCompra{
			MedioPagoID: p.medio.ID, Nombre: p.medio.Nombre, Tipo: p.medio.Tipo, Monto: monto,
		})
		suma += monto
	}
	if len(pagados) == 0 {
		return nil, 0, nil
	}
	suma = inventario.Redondear(suma, 2)

	if credito && suma > total-0.009 {
		return nil, 0, falla.Campo("pagos", "Con lo que pagas ya cubres la compra: quita \"Al crédito\".")
	}
	if !credito && math.Abs(suma-total) > 0.011 {
		return nil, 0, falla.Campo("pagos", "Los pagos suman S/ "+inventario.Soles(suma)+" y la compra es de S/ "+inventario.Soles(total)+".")
	}

	return pagados, suma, nil
}

func movimientos(ctx context.Context, usuario *models.User, compra int64, resultados []inventario.Resultado) error {
	fecha := date.Now(ctx)
	for _, r := range resultados {
		sunat, igv := r.UnidadSunat, r.Producto.TipoIgv
		fila := models.Movimiento{
			EmpresaID: *usuario.EmpresaID, UsuarioID: &usuario.ID, CompraID: &compra,
			Tipo: models.MovCompra, Fecha: fecha,
			ProductoID:     r.Producto.ID,
			ProductoNombre: r.Producto.Nombre, PresentacionNombre: r.Presentacion,
			CodigoSunat: &sunat, TipoIgv: &igv,
			Cantidad: r.Cantidad, UnidadesBase: r.UnidadesBase, Importe: r.Importe,
			StockResultante: r.StockResultante,
		}
		if err := model.Create(ctx, &fila); err != nil {
			return err
		}
	}

	return nil
}

// Registrar guarda la compra. Devuelve false si esa referencia ya existía.
func Registrar(ctx context.Context, usuario *models.User, nueva Nueva) (int64, bool, error) {
	// Si la app reintenta, se devuelve la compra ya guardada.
	if id, err := yaRegistrada(ctx, usuario, nueva.Referencia); err != nil || id != 0 {
		return id, false, err
	}

	var proveedor *models.Contacto
	if nueva.ProveedorID != nil {
		var err error
		if proveedor, err = contactos.Exigir(ctx, models.Proveedor, *nueva.ProveedorID, "proveedor_id"); err != nil {
			return 0, false, err
		}
	}
	if nueva.Credito && proveedor == nil {
		return 0, false, falla.Campo("proveedor_id", "Para comprar al crédito elige el proveedor.")
	}
	pagos, err := metodos(ctx, usuario, nueva.Pagos)
	if err != nil {
		return 0, false, err
	}

	var ingresados productos
	id, err := db.TransactionValueWithAttempts(ctx, 3, func(ctx context.Context) (int64, error) {
		// El turno se toma antes que los productos, igual que al vender.
		var turno *models.Caja
		conEfectivo := slices.ContainsFunc(pagos, func(p metodo) bool { return p.medio.Tipo == models.Efectivo })
		if conEfectivo && nueva.DeCaja {
			var err error
			if turno, err = caja.TomarTurno(ctx, usuario); err != nil {
				return 0, err
			}
			if turno == nil {
				return 0, falla.Campo("de_caja", "La caja está cerrada: ábrela o indica que el dinero no salió de ella.")
			}
		}

		resultados, todos, err := calcular(ctx, nueva.Lineas, !nueva.PorRecibir)
		if err != nil {
			return 0, err
		}
		total := sumar(resultados)
		pagados, suma, err := repartir(pagos, total, nueva.Credito)
		if err != nil {
			return 0, err
		}
		if !nueva.PorRecibir {
			if err := guardar(ctx, todos); err != nil {
				return 0, err
			}
			ingresados = todos
		}
		fecha := date.Now(ctx)

		compra := models.Compra{
			EmpresaID: *usuario.EmpresaID, UsuarioID: &usuario.ID, ProveedorID: nueva.ProveedorID,
			Fecha: fecha, Total: total,
		}
		if nueva.Referencia != "" {
			compra.ReferenciaExterna = &nueva.Referencia
		}
		if n := len(pagados); n > 0 {
			nombres := make([]string, n)
			for i, p := range pagados {
				nombres[i] = p.Nombre
			}
			nombre := inventario.Recortar(strings.Join(nombres, " + "), 60)
			compra.MedioPagoNombre = &nombre
			if n == 1 {
				compra.MedioPagoID, compra.MedioPagoTipo = &pagados[0].MedioPagoID, &pagados[0].Tipo
			}
			compra.Pagos = &db.JSON[[]models.PagoDeCompra]{V: pagados}
		}
		// De la caja sale solo la parte en efectivo.
		if turno != nil {
			efectivo := 0.0
			for _, p := range pagados {
				if p.Tipo == models.Efectivo {
					efectivo += p.Monto
				}
			}
			motivo := "Compra de mercadería"
			if proveedor != nil {
				motivo = "Compra a " + proveedor.Nombre
			}
			salida, err := caja.RegistrarAutomatico(ctx, usuario, turno, models.Egreso,
				inventario.Redondear(efectivo, 2), inventario.Recortar(motivo, 150))
			if err != nil {
				return 0, err
			}
			compra.CajaMovimientoID = &salida.ID
		}
		if nueva.PorRecibir {
			faltan := make([]models.PorLlegar, len(resultados))
			for i, r := range resultados {
				faltan[i] = models.PorLlegar{
					PresentacionID: nueva.Lineas[i].PresentacionID, Cantidad: r.Cantidad, CostoTotal: r.Importe,
					Producto: r.Producto.Nombre, Presentacion: r.Presentacion, Pedido: &r.Cantidad,
				}
			}
			compra.PorRecibir = &db.JSON[[]models.PorLlegar]{V: faltan}
		} else {
			compra.RecibidaEl = &fecha
		}
		if err := model.Create(ctx, &compra); err != nil {
			return 0, err
		}
		if !nueva.PorRecibir {
			if err := movimientos(ctx, usuario, compra.ID, resultados); err != nil {
				return 0, err
			}
		}

		// Al crédito queda por pagar.
		if nueva.Credito {
			deuda := models.Deuda{
				EmpresaID: *usuario.EmpresaID, ProveedorID: proveedor.ID, CompraID: &compra.ID, UsuarioID: &usuario.ID,
				Concepto: "Compra del " + fecha.Format("02/01/2006"),
				Monto:    inventario.Redondear(total-suma, 2), Fecha: fecha, Vence: nueva.Vence,
			}
			if err := model.Create(ctx, &deuda); err != nil {
				return 0, err
			}
		}

		return compra.ID, nil
	})
	// Dos reintentos a la vez con la misma referencia: gana el primero.
	if db.IsUniqueViolation(err) {
		if anterior, otro := yaRegistrada(ctx, usuario, nueva.Referencia); otro != nil || anterior != 0 {
			return anterior, false, otro
		}
	}

	if err == nil {
		avisos.StockDe(ctx, *usuario.EmpresaID, ingresados)
	}

	return id, err == nil, err
}

func bloquear(ctx context.Context, id int64) (*models.Compra, error) {
	compra, err := inquilino.Consulta[models.Compra](ctx).LockForUpdate().Find(ctx, id)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, falla.NoEncontrado()
	}

	return &compra, err
}

func lista[T any](columna *db.JSON[[]T]) []T {
	if columna == nil {
		return nil
	}

	return columna.V
}

func exigirVigente(compra *models.Compra) error {
	if compra.AnuladaEl != nil {
		return falla.Campo("compra", "Esa compra está anulada.")
	}

	return nil
}

func numero(v float64) string { return strconv.FormatFloat(v, 'f', -1, 64) }

// Recibir pone en el almacén lo que llegó. Sin llegadas, todo lo que faltaba.
func Recibir(ctx context.Context, usuario *models.User, id int64, referencia string, llegadas []Llegada) error {
	var recibidos productos
	err := db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		compra, err := bloquear(ctx, id)
		if err != nil {
			return err
		}
		if err := exigirVigente(compra); err != nil {
			return err
		}
		recepciones := lista(compra.Recepciones)
		repetida := referencia != "" && slices.ContainsFunc(recepciones, func(r models.Recepcion) bool {
			return r.Referencia != nil && *r.Referencia == referencia
		})
		if compra.PorRecibir == nil || repetida {
			return nil
		}

		faltan := compra.PorRecibir.V
		if llegadas == nil {
			for i, l := range faltan {
				if l.Cantidad != 0 {
					llegadas = append(llegadas, Llegada{i, l.Cantidad})
				}
			}
		}

		var llegan []Linea
		for _, llegada := range llegadas {
			if llegada.Indice < 0 || llegada.Indice >= len(faltan) {
				return falla.Campo("lineas", "Esa línea no es de esta compra.")
			}
			linea := &faltan[llegada.Indice]
			cantidad := llegada.Cantidad
			if cantidad > linea.Cantidad+0.0005 {
				return falla.Campo("lineas", linea.Producto+": solo faltan "+numero(linea.Cantidad)+" por llegar.")
			}

			todo := math.Abs(cantidad-linea.Cantidad) < 0.0005
			costo := linea.CostoTotal
			if !todo {
				costo = inventario.Redondear(linea.CostoTotal*cantidad/linea.Cantidad, 2)
			}
			llegan = append(llegan, Linea{PresentacionID: linea.PresentacionID, Cantidad: cantidad, CostoTotal: &costo})

			if linea.Pedido == nil {
				pedido := linea.Cantidad
				linea.Pedido = &pedido
			}
			if todo {
				linea.Cantidad = 0
			} else {
				linea.Cantidad = inventario.Redondear(linea.Cantidad-cantidad, 3)
			}
			linea.CostoTotal = inventario.Redondear(linea.CostoTotal-costo, 2)
		}
		if len(llegan) == 0 {
			return falla.Campo("lineas", "Escribe cuánto llegó.")
		}

		resultados, todos, err := calcular(ctx, llegan, true)
		if err != nil {
			return err
		}
		if err := guardar(ctx, todos); err != nil {
			return err
		}
		recibidos = todos
		if err := movimientos(ctx, usuario, compra.ID, resultados); err != nil {
			return err
		}

		var anotada *string
		if referencia != "" {
			anotada = &referencia
		}
		compra.Recepciones = &db.JSON[[]models.Recepcion]{V: append(recepciones, models.Recepcion{
			Referencia: anotada, Fecha: date.Now(ctx).Format(respuesta.FechaHora), UsuarioID: usuario.ID,
		})}
		if !slices.ContainsFunc(faltan, func(l models.PorLlegar) bool { return l.Cantidad > 0 }) {
			ahora := date.Now(ctx)
			compra.PorRecibir, compra.RecibidaEl = nil, &ahora
		}

		return model.Save(ctx, compra)
	})
	if err == nil {
		avisos.StockDe(ctx, *usuario.EmpresaID, recibidos)
	}

	return err
}

// Finalizar cierra una compra que no va a llegar completa.
func Finalizar(ctx context.Context, usuario *models.User, id int64, motivo string, reembolso *Reembolso) error {
	return db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		turno, err := turnoPara(ctx, usuario, reembolso)
		if err != nil {
			return err
		}
		compra, err := bloquear(ctx, id)
		if err != nil {
			return err
		}
		if err := exigirVigente(compra); err != nil {
			return err
		}
		if compra.PorRecibir == nil {
			// Ya se cerró: es un reintento.
			if len(lista(compra.NoLlego)) > 0 {
				return nil
			}

			return falla.Campo("compra", "Esa compra ya llegó completa.")
		}

		var faltaron []models.NoLlego
		valor := 0.0
		for _, l := range compra.PorRecibir.V {
			if l.Cantidad > 0 {
				faltaron = append(faltaron, models.NoLlego{
					Producto: l.Producto, Presentacion: l.Presentacion, Cantidad: l.Cantidad, Importe: l.CostoTotal,
				})
				valor += l.CostoTotal
			}
		}
		valor = inventario.Redondear(valor, 2)
		devolucion, err := ajustarDinero(ctx, usuario, compra.ID, valor, reembolso, turno)
		if err != nil {
			return err
		}
		devolucion.Tipo, devolucion.Motivo = "no_llego", motivo

		ahora := date.Now(ctx)
		compra.Total = inventario.Redondear(compra.Total-valor, 2)
		compra.PorRecibir, compra.RecibidaEl = nil, &ahora
		compra.NoLlego = &db.JSON[[]models.NoLlego]{V: faltaron}
		compra.Devoluciones = &db.JSON[[]models.Devolucion]{V: append(lista(compra.Devoluciones), devolucion)}

		return model.Save(ctx, compra)
	})
}

// LineaADevolver es cuánto se regresa de una línea recibida.
type LineaADevolver = models.LineaDevuelta

// Devolver regresa mercadería al proveedor.
func Devolver(ctx context.Context, usuario *models.User, id int64, referencia, motivo string, pedidas []LineaADevolver, reembolso *Reembolso) error {
	var devueltos productos
	err := db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		// El turno se toma antes que los productos, igual que al vender.
		turno, err := turnoPara(ctx, usuario, reembolso)
		if err != nil {
			return err
		}
		compra, err := bloquear(ctx, id)
		if err != nil {
			return err
		}
		if err := exigirVigente(compra); err != nil {
			return err
		}
		anteriores := lista(compra.Devoluciones)
		if referencia != "" && slices.ContainsFunc(anteriores, func(d models.Devolucion) bool {
			return d.Referencia != nil && *d.Referencia == referencia
		}) {
			return nil
		}

		lineas, todos, err := recibidas(ctx, compra.ID)
		if err != nil {
			return err
		}
		tocados := productos{}
		var filas []models.Movimiento
		valor := 0.0
		for _, pedida := range pedidas {
			i := slices.IndexFunc(lineas, func(l models.Movimiento) bool { return l.ID == pedida.LineaID })
			if i < 0 {
				return falla.Campo("lineas", "Esa línea no es de esta compra.")
			}
			linea := lineas[i]
			queda := linea.Cantidad
			for _, d := range anteriores {
				for _, devuelta := range d.Lineas {
					if devuelta.LineaID == linea.ID {
						queda -= devuelta.Cantidad
					}
				}
			}
			queda = inventario.Redondear(queda, 3)
			if pedida.Cantidad > queda+0.0005 {
				return falla.Campo("lineas", linea.ProductoNombre+": de esta compra puedes devolver hasta "+numero(queda)+".")
			}

			unidades := inventario.Redondear(linea.UnidadesBase*pedida.Cantidad/linea.Cantidad, 3)
			importe := inventario.Redondear(linea.Importe*pedida.Cantidad/linea.Cantidad, 2)
			producto := todos[linea.ProductoID]
			if err := inventario.Retirar(producto, unidades, importe); err != nil {
				return falla.Campo("lineas", producto.Nombre+": ya no tienes esa cantidad en stock para devolverla.")
			}
			tocados[producto.ID] = producto
			valor = inventario.Redondear(valor+importe, 2)
			fila := deshacer(ctx, usuario, linea, producto, inventario.Recortar("Devolución: "+motivo, 150))
			fila.Cantidad, fila.UnidadesBase, fila.Importe = pedida.Cantidad, unidades, importe
			filas = append(filas, fila)
		}

		if err := guardar(ctx, tocados); err != nil {
			return err
		}
		devueltos = tocados
		for i := range filas {
			if err := model.Create(ctx, &filas[i]); err != nil {
				return err
			}
		}
		devolucion, err := ajustarDinero(ctx, usuario, compra.ID, valor, reembolso, turno)
		if err != nil {
			return err
		}
		devolucion.Tipo, devolucion.Motivo, devolucion.Lineas = "devolucion", motivo, pedidas
		if referencia != "" {
			devolucion.Referencia = &referencia
		}
		compra.Total = inventario.Redondear(compra.Total-valor, 2)
		compra.Devoluciones = &db.JSON[[]models.Devolucion]{V: append(anteriores, devolucion)}

		return model.Save(ctx, compra)
	})
	if err == nil {
		avisos.StockDe(ctx, *usuario.EmpresaID, devueltos)
	}

	return err
}

// Las líneas que entraron y sus productos, bloqueados.
func recibidas(ctx context.Context, compra int64) ([]models.Movimiento, productos, error) {
	lineas, err := inquilino.Consulta[models.Movimiento](ctx).WhereEq("compra_id", compra).
		WhereEq("tipo", models.MovCompra).OrderBy("id").Get(ctx)
	if err != nil {
		return nil, nil, err
	}
	ids := make([]int64, len(lineas))
	for i, l := range lineas {
		ids[i] = l.ProductoID
	}
	todos, err := cargar(ctx, ids, true)

	return lineas, todos, err
}

// La fila del kárdex que saca lo que esa línea metió.
func deshacer(ctx context.Context, usuario *models.User, linea models.Movimiento, producto *models.Producto, motivo string) models.Movimiento {
	return models.Movimiento{
		EmpresaID: linea.EmpresaID, ProductoID: linea.ProductoID, CompraID: linea.CompraID,
		ProductoNombre: linea.ProductoNombre, PresentacionNombre: linea.PresentacionNombre,
		CodigoSunat: linea.CodigoSunat, TipoIgv: linea.TipoIgv, Suelto: linea.Suelto,
		Cantidad: linea.Cantidad, UnidadesBase: linea.UnidadesBase, Importe: linea.Importe,
		UsuarioID: &usuario.ID, Tipo: models.MovAnulacionCompra, Fecha: date.Now(ctx),
		StockResultante: producto.Stock, Motivo: &motivo,
	}
}

// Reembolsar anota que el proveedor devolvió lo que debía.
func Reembolsar(ctx context.Context, usuario *models.User, id int64, reembolso Reembolso) error {
	return db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		turno, err := turnoPara(ctx, usuario, &reembolso)
		if err != nil {
			return err
		}
		compra, err := bloquear(ctx, id)
		if err != nil {
			return err
		}
		devoluciones := lista(compra.Devoluciones)
		pendiente := 0.0
		for _, d := range devoluciones {
			if d.Reembolso == nil {
				pendiente += d.PorCobrar
			}
		}
		// Nada pendiente: es un reintento.
		if pendiente = inventario.Redondear(pendiente, 2); pendiente <= 0 {
			return nil
		}
		recibido, err := recibirPlata(ctx, usuario, pendiente, reembolso, turno)
		if err != nil {
			return err
		}
		for i := range devoluciones {
			if devoluciones[i].Reembolso == nil && devoluciones[i].PorCobrar > 0 {
				devoluciones[i].Reembolso = recibido
			}
		}
		compra.Devoluciones = &db.JSON[[]models.Devolucion]{V: devoluciones}

		return model.Save(ctx, compra)
	})
}

// Lo que no llegó o se devuelve primero baja la deuda; lo que ya se había pagado
// queda por cobrarle al proveedor, o entra ahora si ya lo devolvió.
func ajustarDinero(ctx context.Context, usuario *models.User, compra int64, valor float64, reembolso *Reembolso, turno *models.Caja) (models.Devolucion, error) {
	var vacia models.Devolucion
	baja := 0.0
	deuda, err := inquilino.Consulta[models.Deuda](ctx).WhereEq("compra_id", compra).LockForUpdate().With("abonos").First(ctx)
	switch {
	case errors.Is(err, sql.ErrNoRows):
	case err != nil:
		return vacia, err
	case deuda.AnuladaEl == nil:
		abonado := inventario.Redondear(deuda.Pagado(), 2)
		baja = inventario.Redondear(min(valor, max(0, deuda.Monto-abonado)), 2)
		deuda.Monto = inventario.Redondear(deuda.Monto-baja, 2)
		if deuda.Monto < 0.005 {
			ahora := date.Now(ctx)
			deuda.AnuladaEl = &ahora
		}
		if err := model.Save(ctx, &deuda); err != nil {
			return vacia, err
		}
	}

	d := models.Devolucion{
		Fecha: date.Now(ctx).Format(respuesta.FechaHora), UsuarioID: usuario.ID,
		Valor: valor, DeDeuda: baja, PorCobrar: inventario.Redondear(valor-baja, 2),
	}
	if d.PorCobrar > 0 && reembolso != nil {
		d.Reembolso, err = recibirPlata(ctx, usuario, d.PorCobrar, *reembolso, turno)

		return d, err
	}

	return d, nil
}

// La caja abierta, si el reembolso va a ella.
func turnoPara(ctx context.Context, usuario *models.User, reembolso *Reembolso) (*models.Caja, error) {
	if reembolso == nil || !reembolso.ACaja {
		return nil, nil
	}
	turno, err := caja.TomarTurno(ctx, usuario)
	if err == nil && turno == nil {
		err = falla.Campo("a_caja", "La caja está cerrada: ábrela o indica que el dinero no entró a ella.")
	}

	return turno, err
}

func recibirPlata(ctx context.Context, usuario *models.User, monto float64, reembolso Reembolso, turno *models.Caja) (*models.Reembolso, error) {
	medio, err := mediospago.ParaCobrar(ctx, usuario, reembolso.MedioPagoID)
	if err != nil {
		return nil, err
	}
	if medio.Tipo == models.Credito {
		return nil, falla.Campo("medio_pago_id", "Elige con qué te lo devolvió.")
	}
	recibido := &models.Reembolso{Medio: medio.Nombre, Fecha: date.Now(ctx).Format(respuesta.FechaHora)}
	if turno != nil && medio.Tipo == models.Efectivo {
		movimiento, err := caja.RegistrarAutomatico(ctx, usuario, turno, models.Ingreso, monto, "Devolución de un proveedor")
		if err != nil {
			return nil, err
		}
		recibido.CajaMovimientoID = &movimiento.ID
	}

	return recibido, nil
}

// Anular deshace una compra entera.
func Anular(ctx context.Context, usuario *models.User, id int64, motivo string) error {
	var retirados productos
	err := db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		compra, err := bloquear(ctx, id)
		if err != nil {
			return err
		}
		if compra.AnuladaEl != nil {
			return nil
		}
		if len(lista(compra.Devoluciones)) > 0 {
			return falla.Campo("compra", "Esta compra ya tiene devoluciones o se cerró incompleta: no se puede anular entera.")
		}

		var deuda *models.Deuda
		suya, err := inquilino.Consulta[models.Deuda](ctx).WhereEq("compra_id", compra.ID).With("abonos").First(ctx)
		if err == nil {
			deuda = &suya
		} else if !errors.Is(err, sql.ErrNoRows) {
			return err
		}
		if deuda != nil && len(deuda.Abonos) > 0 {
			return falla.Campo("compra", "Tiene pagos registrados: anúlalos primero en Cuentas por pagar.")
		}

		// Lo pagado con efectivo de la caja vuelve a ella.
		if compra.CajaMovimientoID != nil {
			salida, err := inquilino.Consulta[models.CajaMovimiento](ctx).Find(ctx, *compra.CajaMovimientoID)
			if err != nil {
				return err
			}
			if err := caja.Revertir(ctx, usuario, &salida, salida.Monto, "Compra anulada"); err != nil {
				return err
			}
		}

		lineas, todos, err := recibidas(ctx, compra.ID)
		if err != nil {
			return err
		}
		filas := make([]models.Movimiento, len(lineas))
		for i, linea := range lineas {
			producto := todos[linea.ProductoID]
			if err := inventario.Retirar(producto, linea.UnidadesBase, linea.Importe); err != nil {
				return falla.Campo("compra", producto.Nombre+": "+err.Error())
			}
			filas[i] = deshacer(ctx, usuario, linea, producto, motivo)
		}
		if err := guardar(ctx, todos); err != nil {
			return err
		}
		retirados = todos
		for i := range filas {
			if err := model.Create(ctx, &filas[i]); err != nil {
				return err
			}
		}

		ahora := date.Now(ctx)
		if deuda != nil {
			deuda.AnuladaEl = &ahora
			if err := model.Save(ctx, deuda); err != nil {
				return err
			}
		}
		compra.AnuladaEl, compra.AnuladaPor, compra.MotivoAnulacion = &ahora, &usuario.ID, &motivo

		return model.Save(ctx, compra)
	})
	if err == nil {
		avisos.StockDe(ctx, *usuario.EmpresaID, retirados)
	}

	return err
}
