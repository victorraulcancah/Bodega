package productos

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"net/http"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"go.laravel.com/date"
	"go.laravel.com/db"
	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/acceso"
	"app/avisos"
	"app/falla"
	"app/inquilino"
	"app/inventario"
	"app/models"
	"app/planes"
	"app/respuesta"
)

type Filtro struct {
	Buscar    *string `json:"buscar"`
	PorPagina *int    `json:"por_pagina"`
	// Solo lo cambiado desde entonces: el "ahora" de una respuesta anterior.
	Desde *string `json:"desde"`
}

func (f *Filtro) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Buscar, rule.Max(100)),
		rule.Field(&f.PorPagina, rule.Between(1, 200)).Label("por pagina"),
		rule.Field(&f.Desde, rule.DateFormat(fechaHora)),
	)
}

const fechaHora = "2006-01-02 15:04:05"

// cambiados deja los productos tocados desde entonces: ellos, sus presentaciones
// o los nombres de su categoría y marca. Lo relacionado se busca antes: es mucho
// más rápido que preguntarlo producto por producto.
func cambiados(r *web.Request, desde string) (func(*model.Builder[models.Producto]) *model.Builder[models.Producto], error) {
	conPresentacion, err := inquilino.Consulta[models.Presentacion](r).Where("updated_at", ">=", desde).
		Pluck[int64](r, "producto_id")
	if err != nil {
		return nil, err
	}
	renombradas, err := inquilino.Consulta[models.Clasificacion](r).Where("updated_at", ">=", desde).
		Pluck[int64](r, "id")
	if err != nil {
		return nil, err
	}

	return func(q *model.Builder[models.Producto]) *model.Builder[models.Producto] {
		q = q.Where("updated_at", ">=", desde)
		enLista := func(columna string, ids []int64) {
			if len(ids) > 0 {
				q = q.OrWhereGroup(func(g *model.Builder[models.Producto]) *model.Builder[models.Producto] {
					return g.WhereIn(columna, ids)
				})
			}
		}
		enLista("id", conPresentacion)
		for _, columna := range []string{"categoria_id", "subcategoria_id", "marca_id", "submarca_id"} {
			enLista(columna, renombradas)
		}

		return q
	}, nil
}

func Index(r *web.Request) *web.Response {
	filtro, err := respuesta.Filtros[Filtro](r)
	if err != nil {
		return web.Fail(err)
	}
	// La hora se toma antes de leer, con un margen para lo que se esté guardando.
	ahora := date.Now(r).Add(-time.Minute).Format(fechaHora)
	consulta := inquilino.Consulta[models.Producto](r).WhereEq("activo", true)
	if filtro.Desde != nil {
		soloCambiados, err := cambiados(r, *filtro.Desde)
		if err != nil {
			return web.Fail(err)
		}
		consulta = consulta.WhereGroup(soloCambiados)
	}
	if filtro.Buscar != nil && *filtro.Buscar != "" {
		texto := *filtro.Buscar
		consulta = consulta.WhereGroup(func(q *model.Builder[models.Producto]) *model.Builder[models.Producto] {
			porNombre := func(c *model.Builder[models.Clasificacion]) *model.Builder[models.Clasificacion] {
				return c.WhereContains("nombre", texto)
			}

			return q.WhereContains("nombre", texto).
				OrHasWhere("marca", porNombre).
				OrHasWhere("categoria", porNombre).
				OrHasWhere("presentaciones", func(p *model.Builder[models.Presentacion]) *model.Builder[models.Presentacion] {
					return p.WhereEq("codigo_barras", texto)
				})
		})
	}

	por := 50
	if filtro.PorPagina != nil {
		por = *filtro.PorPagina
	}
	pagina, err := consulta.With(relaciones...).OrderBy("nombre").Paginate(r, r.Page(por))
	if err != nil {
		return web.Fail(err)
	}
	costos, err := veCostos(r)
	if err != nil {
		return web.Fail(err)
	}
	var filas []salida
	for _, p := range pagina.Items() {
		filas = append(filas, presentar(&p, costos))
	}

	// Con cuántos hay, el teléfono nota si alguno se eliminó y lo pide todo. Sin
	// filtros ya los contó la paginación.
	activos := pagina.Total()
	if filtro.Desde != nil || (filtro.Buscar != nil && *filtro.Buscar != "") {
		total, err := inquilino.Consulta[models.Producto](r).WhereEq("activo", true).Count(r)
		if err != nil {
			return web.Fail(err)
		}
		activos = int(total)
	}

	return respuesta.Pagina(pagina, filas, map[string]any{"ahora": ahora, "activos": activos})
}

// Responde el producto recién leído, con lo que se le añada.
func responder(r *web.Request, id int64, extra map[string]any) *web.Response {
	producto, err := inquilino.Buscar[models.Producto](r, id, relaciones...)
	if err != nil {
		return web.Fail(err)
	}
	costos, err := veCostos(r)
	if err != nil {
		return web.Fail(err)
	}
	cuerpo := map[string]any{"data": presentar(producto, costos)}
	for clave, valor := range extra {
		cuerpo[clave] = valor
	}

	return web.JSON(cuerpo)
}

func Show(r *web.Request) *web.Response {
	producto, err := inquilino.DeRuta[models.Producto](r, "producto")
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, producto.ID, nil)
}

// PorCodigo es el producto del código leído y cuál presentación es.
func PorCodigo(r *web.Request) *web.Response {
	p, err := porCodigo(r, r.PathValue("codigo"))
	if err != nil {
		return web.Fail(err)
	}
	if p == nil {
		return web.Fail(&falla.Falla{Estado: http.StatusNotFound, Mensaje: "El código no está registrado."})
	}

	return responder(r, p.ProductoID, map[string]any{"presentacion_id": p.ID})
}

func porCodigo(ctx context.Context, codigo string) (*models.Presentacion, error) {
	codigo = strings.TrimSpace(codigo)
	if codigo == "" {
		return nil, nil
	}
	p, err := inquilino.Consulta[models.Presentacion](ctx).WhereEq("codigo_barras", codigo).First(ctx)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}

	return &p, err
}

type PresentacionForm struct {
	ID           *int64   `json:"id"`
	Nombre       string   `json:"nombre"`
	CodigoSunat  *string  `json:"codigo_sunat"`
	Factor       *float64 `json:"factor"`
	SeCompra     *bool    `json:"se_compra"`
	SeVende      *bool    `json:"se_vende"`
	PrecioVenta  *float64 `json:"precio_venta"`
	CodigoBarras *string  `json:"codigo_barras"`
}

func (f *PresentacionForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Nombre, rule.Required, rule.Max(60)).Label("nombre de la presentación"),
		rule.Field(&f.CodigoSunat, rule.Max(5)),
		rule.Field(&f.Factor, rule.Required, rule.Min(0.001), rule.Max(100000.0)).Label("contenido de la presentación"),
		rule.Field(&f.SeCompra, rule.Required),
		rule.Field(&f.SeVende, rule.Required),
		rule.Field(&f.PrecioVenta, rule.Min(0.0), rule.Max(9999999.0)).Label("precio de venta"),
		rule.Field(&f.CodigoBarras, rule.Max(64)).Label("código de barras"),
	)
}

type Form struct {
	Nombre         string             `json:"nombre"`
	CategoriaID    *int64             `json:"categoria_id"`
	SubcategoriaID *int64             `json:"subcategoria_id"`
	MarcaID        *int64             `json:"marca_id"`
	SubmarcaID     *int64             `json:"submarca_id"`
	UnidadBase     string             `json:"unidad_base"`
	TipoIgv        *string            `json:"tipo_igv"`
	Presentaciones []PresentacionForm `json:"presentaciones"`
}

func (f *Form) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Nombre, rule.Required, rule.Max(150)).Label("nombre"),
		rule.Field(&f.CategoriaID, rule.Required).Label("categoría"),
		rule.Field(&f.UnidadBase, rule.Required, rule.In(models.Unidades...)).Label("unidad"),
		rule.Field(&f.TipoIgv, rule.In("gravado", "exonerado", "inafecto")),
		rule.Field(&f.Presentaciones, rule.Required, rule.Max(30)),
	)
}

func Store(r *web.Request) *web.Response {
	form, err := r.Validate[Form]()
	if err != nil {
		return web.Fail(err)
	}
	if err := codigosRepetidos(form.Presentaciones); err != nil {
		return web.Fail(err)
	}
	usuario := models.CurrentUser(r)
	nombre := strings.TrimSpace(form.Nombre)
	if err := nombreLibre(r, nombre, 0); err != nil {
		return web.Fail(err)
	}
	if err := exigirLugar(r, usuario); err != nil {
		return web.Fail(err)
	}
	if err := validarClasificaciones(r, &form); err != nil {
		return web.Fail(err)
	}
	presentaciones, err := preparar(r, form.UnidadBase, form.Presentaciones, nil)
	if err != nil {
		return web.Fail(err)
	}

	producto := models.Producto{
		EmpresaID: *usuario.EmpresaID, Nombre: nombre, CategoriaID: form.CategoriaID,
		SubcategoriaID: form.SubcategoriaID, MarcaID: form.MarcaID, SubmarcaID: form.SubmarcaID,
		UnidadBase: form.UnidadBase, TipoIgv: "gravado", Activo: true,
	}
	if form.TipoIgv != nil {
		producto.TipoIgv = *form.TipoIgv
	}
	err = db.Transaction(r, func(ctx context.Context) error {
		if err := model.Create(ctx, &producto); err != nil {
			return err
		}
		for _, p := range presentaciones {
			p.ProductoID, p.EmpresaID = producto.ID, producto.EmpresaID
			if err := model.Create(ctx, &p); err != nil {
				return err
			}
		}

		return nil
	})
	// Alguien guardó el mismo nombre o código en el mismo instante.
	if db.IsUniqueViolation(err) {
		return web.Invalid("nombre", "Ese nombre o código de barras ya está registrado.")
	}
	if err != nil {
		return web.Fail(err)
	}

	avisarStock(r, producto.ID)

	return responder(r, producto.ID, nil).WithStatus(http.StatusCreated)
}

func Update(r *web.Request) *web.Response {
	producto, err := inquilino.DeRuta[models.Producto](r, "producto")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[Form]()
	if err != nil {
		return web.Fail(err)
	}
	if err := codigosRepetidos(form.Presentaciones); err != nil {
		return web.Fail(err)
	}
	if err := exigirActivo(producto); err != nil {
		return web.Fail(err)
	}
	nombre := strings.TrimSpace(form.Nombre)
	if err := nombreLibre(r, nombre, producto.ID); err != nil {
		return web.Fail(err)
	}
	if err := validarClasificaciones(r, &form); err != nil {
		return web.Fail(err)
	}
	if form.UnidadBase != producto.UnidadBase {
		movido, err := tieneMovimientos(r, producto.ID)
		if err != nil {
			return web.Fail(err)
		}
		if producto.Stock > 0 || movido {
			return web.Invalid("unidad_base", "La unidad no se cambia cuando el producto ya tiene movimientos.")
		}
	}
	presentaciones, err := preparar(r, form.UnidadBase, form.Presentaciones, producto)
	if err != nil {
		return web.Fail(err)
	}

	cambios := db.Values{
		"nombre": nombre, "categoria_id": form.CategoriaID, "subcategoria_id": form.SubcategoriaID,
		"marca_id": form.MarcaID, "submarca_id": form.SubmarcaID, "unidad_base": form.UnidadBase,
	}
	if form.TipoIgv != nil {
		cambios["tipo_igv"] = *form.TipoIgv
	}
	err = db.Transaction(r, func(ctx context.Context) error {
		if _, err := inquilino.Consulta[models.Producto](ctx).WhereEq("id", producto.ID).Update(ctx, cambios); err != nil {
			return err
		}

		return sincronizar(ctx, producto, presentaciones)
	})
	if db.IsUniqueViolation(err) {
		return web.Invalid("nombre", "Ese nombre o código de barras ya está registrado.")
	}
	if err != nil {
		return web.Fail(err)
	}

	avisarStock(r, producto.ID)

	return responder(r, producto.ID, nil)
}

func sincronizar(ctx context.Context, producto *models.Producto, presentaciones []models.Presentacion) error {
	propias := func() *model.Builder[models.Presentacion] {
		return inquilino.Consulta[models.Presentacion](ctx).WhereEq("producto_id", producto.ID)
	}
	var quedan []int64
	for _, p := range presentaciones {
		if p.ID != 0 {
			quedan = append(quedan, p.ID)
		}
	}
	quitar := propias()
	if len(quedan) > 0 {
		quitar = quitar.WhereNotIn("id", quedan)
	}
	if _, err := quitar.Delete(ctx); err != nil {
		return err
	}
	// Se vacían primero: dos presentaciones pueden intercambiar sus códigos.
	if _, err := propias().Update(ctx, db.Values{"codigo_barras": nil}); err != nil {
		return err
	}

	for _, p := range presentaciones {
		p.ProductoID, p.EmpresaID = producto.ID, producto.EmpresaID
		if p.ID == 0 {
			if err := model.Create(ctx, &p); err != nil {
				return err
			}

			continue
		}
		if _, err := propias().WhereEq("id", p.ID).Update(ctx, db.Values{
			"nombre": p.Nombre, "codigo_sunat": p.CodigoSunat, "factor": p.Factor, "se_compra": p.SeCompra,
			"se_vende": p.SeVende, "precio_venta": p.PrecioVenta, "codigo_barras": p.CodigoBarras,
		}); err != nil {
			return err
		}
	}

	return nil
}

func Destroy(r *web.Request) *web.Response {
	producto, err := inquilino.DeRuta[models.Producto](r, "producto")
	if err != nil {
		return web.Fail(err)
	}
	if err := exigirActivo(producto); err != nil {
		return web.Fail(err)
	}
	if producto.Stock > 0.0005 {
		return web.Invalid("producto", "Aún tiene stock: ajústalo a cero antes de eliminarlo.")
	}
	movido, err := tieneMovimientos(r, producto.ID)
	if err != nil {
		return web.Fail(err)
	}
	if !movido {
		if err := model.Delete(r, producto); err != nil {
			return web.Fail(err)
		}
		// Sin lista: las demás pantallas vuelven a pedir todo y deja de salir.
		avisos.Stock(r, producto.EmpresaID)

		return web.NoContent()
	}

	// El nombre y los códigos quedan libres para otro producto.
	marca := fmt.Sprintf(" (eliminado %d)", producto.ID)
	nombre := []rune(producto.Nombre)
	nombre = nombre[:min(len(nombre), 150-utf8.RuneCountInString(marca))]
	if _, err := inquilino.Consulta[models.Producto](r).WhereEq("id", producto.ID).
		Update(r, db.Values{"activo": false, "nombre": string(nombre) + marca}); err != nil {
		return web.Fail(err)
	}
	if _, err := inquilino.Consulta[models.Presentacion](r).WhereEq("producto_id", producto.ID).
		Update(r, db.Values{"codigo_barras": nil}); err != nil {
		return web.Fail(err)
	}

	avisos.Stock(r, producto.EmpresaID)

	return web.NoContent()
}

type PrecioForm struct {
	PrecioVenta *float64 `json:"precio_venta"`
}

func (f *PrecioForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.PrecioVenta, rule.Required,
			rule.Message(rule.Min(0.000001), "El campo precio debe ser mayor que 0."),
			rule.Max(9999999.0)).Label("precio"),
	)
}

// Precio cambia lo que cuesta una presentación.
func Precio(r *web.Request) *web.Response {
	p, err := inquilino.DeRuta[models.Presentacion](r, "presentacion")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[PrecioForm]()
	if err != nil {
		return web.Fail(err)
	}
	producto, err := inquilino.Buscar[models.Producto](r, p.ProductoID)
	if err != nil {
		return web.Fail(err)
	}
	if err := exigirActivo(producto); err != nil {
		return web.Fail(err)
	}
	if !p.SeVende {
		return web.Invalid("precio_venta", "Esa presentación no se vende.")
	}
	if _, err := inquilino.Consulta[models.Presentacion](r).WhereEq("id", p.ID).
		Update(r, db.Values{"precio_venta": inventario.Redondear(*form.PrecioVenta, 2)}); err != nil {
		return web.Fail(err)
	}

	avisarStock(r, producto.ID)

	return responder(r, producto.ID, nil)
}

type CodigoForm struct {
	CodigoBarras string `json:"codigo_barras"`
}

func (f *CodigoForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.CodigoBarras, rule.Required, rule.Max(64)).Label("código de barras"),
	)
}

// AsignarCodigo registra el código de barras leído.
func AsignarCodigo(r *web.Request) *web.Response {
	p, err := inquilino.DeRuta[models.Presentacion](r, "presentacion")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[CodigoForm]()
	if err != nil {
		return web.Fail(err)
	}
	codigo := strings.TrimSpace(form.CodigoBarras)
	usado, err := porCodigo(r, codigo)
	if err != nil {
		return web.Fail(err)
	}
	if usado != nil && usado.ID != p.ID {
		mensaje, err := yaEsDe(r, codigo, usado)
		if err != nil {
			return web.Fail(err)
		}

		return web.Invalid("codigo_barras", mensaje)
	}
	_, err = inquilino.Consulta[models.Presentacion](r).WhereEq("id", p.ID).Update(r, db.Values{"codigo_barras": codigo})
	if db.IsUniqueViolation(err) {
		return web.Invalid("codigo_barras", "El código "+codigo+" ya está registrado.")
	}
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, p.ProductoID, nil)
}

type AjusteForm struct {
	Stock  *float64 `json:"stock"`
	Motivo string   `json:"motivo"`
}

func (f *AjusteForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Stock, rule.Required, rule.Min(0.0), rule.Max(9999999.0)).Label("stock contado"),
		rule.Field(&f.Motivo, rule.Required, rule.Max(150)).Label("motivo"),
	)
}

// Ajustar corrige el stock tras contar.
func Ajustar(r *web.Request) *web.Response {
	original, err := inquilino.DeRuta[models.Producto](r, "producto")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[AjusteForm]()
	if err != nil {
		return web.Fail(err)
	}
	usuario := models.CurrentUser(r)

	err = db.TransactionWithAttempts(r, 3, func(ctx context.Context) error {
		producto, err := inquilino.Consulta[models.Producto](ctx).LockForUpdate().Find(ctx, original.ID)
		if err != nil {
			return err
		}
		if err := exigirActivo(&producto); err != nil {
			return err
		}
		contado := inventario.Redondear(*form.Stock, 3)
		if !models.Fraccionable(producto.UnidadBase) && math.Abs(contado-math.Round(contado)) > 0.00001 {
			return falla.Campo("stock", "Se cuenta en unidades enteras.")
		}
		diferencia := inventario.Redondear(contado-producto.Stock, 3)
		if math.Abs(diferencia) < 0.0005 {
			return falla.Campo("stock", "Es el mismo stock que ya figura.")
		}
		if _, err := inquilino.Consulta[models.Producto](ctx).WhereEq("id", producto.ID).
			Update(ctx, db.Values{"stock": contado}); err != nil {
			return err
		}
		movimiento := models.Movimiento{
			EmpresaID: producto.EmpresaID, ProductoID: producto.ID, UsuarioID: &usuario.ID,
			Tipo: models.MovAjuste, Fecha: time.Now(), ProductoNombre: producto.Nombre,
			PresentacionNombre: models.MedidaDe(producto.UnidadBase).Nombre,
			// Con signo: negativo es lo que faltaba.
			Cantidad: diferencia, UnidadesBase: diferencia,
			Importe:         inventario.Redondear(math.Abs(diferencia)*producto.CostoPromedio, 2),
			StockResultante: contado, Motivo: &form.Motivo,
		}

		return model.Create(ctx, &movimiento)
	})
	if err != nil {
		return web.Fail(err)
	}

	avisarStock(r, original.ID)

	return responder(r, original.ID, nil)
}

// Almacen dice cuántos productos hay y cuánto valen (a quien ve costos).
func Almacen(r *web.Request) *web.Response {
	productos, err := inquilino.Consulta[models.Producto](r).WhereEq("activo", true).Get(r)
	if err != nil {
		return web.Fail(err)
	}
	sinStock, valor := 0, 0.0
	for _, p := range productos {
		if p.Stock <= 0 {
			sinStock++
		}
		valor += p.Stock * p.CostoPromedio
	}
	costos, err := acceso.Puede(r, models.CurrentUser(r), "ganancias.ver", "compras.crear")
	if err != nil {
		return web.Fail(err)
	}
	resumen := map[string]any{"productos": len(productos), "sin_stock": sinStock, "valor": nil}
	if costos {
		resumen["valor"] = inventario.Redondear(valor, 2)
	}

	return respuesta.Data(resumen)
}

type FiltroKardex struct {
	ProductoID *int64  `json:"producto_id"`
	Tipo       *string `json:"tipo"`
	Desde      *string `json:"desde"`
	Hasta      *string `json:"hasta"`
	PorPagina  *int    `json:"por_pagina"`
}

func (f *FiltroKardex) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Tipo, rule.In(models.TiposDeMovimiento...)).Label("tipo"),
		rule.Field(&f.Desde, rule.DateFormat("2006-01-02")),
		rule.Field(&f.Hasta, rule.DateFormat("2006-01-02")),
		rule.Field(&f.PorPagina, rule.Between(1, 200)).Label("por pagina"),
	)
}

// Kardex es el de toda la bodega.
func Kardex(r *web.Request) *web.Response {
	filtro, err := respuesta.Filtros[FiltroKardex](r)
	if err != nil {
		return web.Fail(err)
	}
	consulta := inquilino.Consulta[models.Movimiento](r).With("producto")
	if filtro.ProductoID != nil {
		consulta = consulta.WhereEq("producto_id", *filtro.ProductoID)
	}
	if filtro.Tipo != nil {
		consulta = consulta.WhereEq("tipo", *filtro.Tipo)
	}
	if filtro.Desde != nil {
		consulta = consulta.Where("fecha", ">=", *filtro.Desde+" 00:00:00")
	}
	if filtro.Hasta != nil {
		consulta = consulta.Where("fecha", "<=", *filtro.Hasta+" 23:59:59")
	}

	return kardex(r, consulta, filtro.PorPagina)
}

// Movimientos es el kárdex de un producto, del más reciente al más antiguo.
func Movimientos(r *web.Request) *web.Response {
	producto, err := inquilino.DeRuta[models.Producto](r, "producto")
	if err != nil {
		return web.Fail(err)
	}
	filtro, err := respuesta.Filtros[Filtro](r)
	if err != nil {
		return web.Fail(err)
	}

	return kardex(r, inquilino.Consulta[models.Movimiento](r).WhereEq("producto_id", producto.ID), filtro.PorPagina)
}

func kardex(r *web.Request, consulta *model.Builder[models.Movimiento], porPagina *int) *web.Response {
	por := 50
	if porPagina != nil {
		por = *porPagina
	}
	pagina, err := consulta.OrderByDesc("id").Paginate(r, r.Page(por))
	if err != nil {
		return web.Fail(err)
	}
	puede, err := PermisosDe(r)
	if err != nil {
		return web.Fail(err)
	}
	var filas []Movimiento
	for _, m := range pagina.Items() {
		filas = append(filas, PresentarMovimiento(m, puede))
	}

	return respuesta.Pagina(pagina, filas, nil)
}

func exigirActivo(p *models.Producto) error {
	if !p.Activo {
		return falla.Campo("producto", "Ese producto fue eliminado.")
	}

	return nil
}

func exigirLugar(r *web.Request, usuario *models.User) error {
	empresa, err := acceso.Empresa(r, usuario)
	if err != nil || empresa == nil {
		return err
	}
	usados, err := inquilino.Consulta[models.Producto](r).WhereEq("activo", true).Count(r)
	if err != nil {
		return err
	}
	plan := planes.De(empresa.Plan)
	if tope := plan.Limites["productos"]; usados >= tope {
		return falla.Denegado("limite_plan", fmt.Sprintf(
			"Tu plan %s permite hasta %d %s. Pide cambiar de plan.", plan.Nombre, tope, planes.Nombres["productos"]))
	}

	return nil
}

func nombreLibre(r *web.Request, nombre string, excepto int64) error {
	existe, err := inquilino.Consulta[models.Producto](r).WhereEq("nombre", nombre).Where("id", "<>", excepto).Exists(r)
	if err == nil && existe {
		return falla.Campo("nombre", "Ya existe un producto con ese nombre.")
	}

	return err
}

func tieneMovimientos(r *web.Request, producto int64) (bool, error) {
	return inquilino.Consulta[models.Movimiento](r).WhereEq("producto_id", producto).Exists(r)
}

// La categoría y la marca son de la bodega, y cada hija es de su padre.
func validarClasificaciones(r *web.Request, form *Form) error {
	for _, par := range []struct {
		campo, campoHija, tipo string
		principal, hija        *int64
	}{
		{"categoria_id", "subcategoria_id", "categoria", form.CategoriaID, form.SubcategoriaID},
		{"marca_id", "submarca_id", "marca", form.MarcaID, form.SubmarcaID},
	} {
		exigir := func(campo string, id int64, padre *int64) error {
			c, err := inquilino.Consulta[models.Clasificacion](r).Find(r, id)
			if err != nil && !errors.Is(err, sql.ErrNoRows) {
				return err
			}
			mismoPadre := (c.PadreID == nil && padre == nil) || (c.PadreID != nil && padre != nil && *c.PadreID == *padre)
			if err != nil || c.Tipo != par.tipo || !mismoPadre {
				return falla.Campo(campo, "La opción elegida no es válida.")
			}

			return nil
		}
		if par.principal != nil {
			if err := exigir(par.campo, *par.principal, nil); err != nil {
				return err
			}
		}
		if par.hija != nil {
			if par.principal == nil {
				return falla.Campo(par.campoHija, "Elige primero la principal.")
			}
			if err := exigir(par.campoHija, *par.hija, par.principal); err != nil {
				return err
			}
		}
	}

	return nil
}

// No se puede repetir un código dentro del mismo producto.
func codigosRepetidos(presentaciones []PresentacionForm) error {
	veces := map[string]int{}
	codigo := func(p PresentacionForm) string {
		if p.CodigoBarras == nil {
			return ""
		}

		return strings.ToLower(strings.TrimSpace(*p.CodigoBarras))
	}
	for _, p := range presentaciones {
		veces[codigo(p)]++
	}
	var errores validation.Errors
	for i, p := range presentaciones {
		if c := codigo(p); c != "" && veces[c] > 1 {
			errores.Add(fmt.Sprintf("presentaciones.%d.codigo_barras", i), "Ese código está repetido en este producto.")
		}
	}
	if len(errores) > 0 {
		return &web.InputError{Fields: errores}
	}

	return nil
}

func preparar(r *web.Request, unidad string, formularios []PresentacionForm, producto *models.Producto) ([]models.Presentacion, error) {
	// Al editar, las que ya son de este producto.
	var propias []int64
	var propio int64
	if producto != nil {
		ids, err := inquilino.Consulta[models.Presentacion](r).WhereEq("producto_id", producto.ID).Pluck[int64](r, "id")
		if err != nil {
			return nil, err
		}
		propias, propio = ids, producto.ID
	}

	bases, seVende, seCompra := 0, false, false
	var listas []models.Presentacion
	for i, f := range formularios {
		campo := func(nombre string) string { return fmt.Sprintf("presentaciones.%d.%s", i, nombre) }
		factor := inventario.Redondear(*f.Factor, 3)
		precio := 0.0
		if *f.SeVende && f.PrecioVenta != nil {
			precio = inventario.Redondear(*f.PrecioVenta, 2)
		}
		codigo := ""
		if f.CodigoBarras != nil {
			codigo = strings.TrimSpace(*f.CodigoBarras)
		}

		if !models.Fraccionable(unidad) && math.Abs(factor-math.Round(factor)) > 0.00001 {
			return nil, falla.Campo(campo("factor"), "Debe contener un número entero de unidades.")
		}
		if *f.SeVende && precio <= 0 {
			return nil, falla.Campo(campo("precio_venta"), "Pon el precio de venta.")
		}
		p := models.Presentacion{
			Nombre: strings.TrimSpace(f.Nombre), CodigoSunat: models.MedidaDe(unidad).CodigoSunat,
			Factor: factor, SeCompra: *f.SeCompra, SeVende: *f.SeVende, PrecioVenta: precio,
		}
		if f.CodigoSunat != nil {
			p.CodigoSunat = *f.CodigoSunat
		}
		if f.ID != nil {
			if !slices.Contains(propias, *f.ID) {
				return nil, falla.Campo(campo("id"), "Esa presentación no es de este producto.")
			}
			p.ID = *f.ID
		}
		if codigo != "" {
			usado, err := porCodigo(r, codigo)
			if err != nil {
				return nil, err
			}
			if usado != nil && usado.ProductoID != propio {
				mensaje, err := yaEsDe(r, codigo, usado)
				if err != nil {
					return nil, err
				}

				return nil, falla.Campo(campo("codigo_barras"), mensaje)
			}
			p.CodigoBarras = &codigo
		}

		if math.Abs(factor-1) < 0.0005 {
			bases++
		}
		seVende, seCompra = seVende || p.SeVende, seCompra || p.SeCompra
		listas = append(listas, p)
	}

	switch {
	case bases != 1:
		return nil, falla.Campo("presentaciones", "Debe haber una sola presentación de 1 (la unidad base).")
	case !seVende:
		return nil, falla.Campo("presentaciones", "Pon el precio de al menos una presentación que se venda.")
	case !seCompra:
		return nil, falla.Campo("presentaciones", "Marca en qué presentación compras el producto.")
	}

	return listas, nil
}

func yaEsDe(r *web.Request, codigo string, p *models.Presentacion) (string, error) {
	producto, err := inquilino.Buscar[models.Producto](r, p.ProductoID)
	if err != nil {
		return "", err
	}

	return fmt.Sprintf("El código %s ya es de %s (%s).", codigo, producto.Nombre, p.Nombre), nil
}

// Con el stock como quedó; si no se puede leer, no se avisa.
func avisarStock(r *web.Request, id int64) {
	producto, err := inquilino.Buscar[models.Producto](r, id)
	if err != nil {
		slog.WarnContext(r, "No se pudo enviar el aviso en vivo", "producto_id", id, "error", err)

		return
	}
	avisos.Stock(r, producto.EmpresaID, producto)
}
