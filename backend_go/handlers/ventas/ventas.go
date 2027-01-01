package ventas

import (
	"net/http"

	"go.laravel.com/db"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/acceso"
	"app/comprobantes"
	"app/handlers/productos"
	"app/inquilino"
	"app/inventario"
	"app/models"
	"app/respuesta"
	"app/ventas"
)

type Filtro struct {
	Desde       *string `json:"desde"`
	Hasta       *string `json:"hasta"`
	MedioPagoID *int64  `json:"medio_pago_id"`
	PorPagina   *int    `json:"por_pagina"`
}

func (f *Filtro) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Desde, rule.DateFormat("2006-01-02")),
		rule.Field(&f.Hasta, rule.DateFormat("2006-01-02")),
		rule.Field(&f.PorPagina, rule.Between(1, 100)).Label("por pagina"),
	)
}

type totales struct {
	Cantidad int64    `json:"cantidad"`
	Total    float64  `json:"total"`
	Ganancia *float64 `json:"ganancia"`
}

// Lista las ventas y, en resumen, el total y la ganancia de lo filtrado.
func listar(r *web.Request, desde, hasta *string, medio, cliente *int64, porPagina int) *web.Response {
	puede, err := productos.PermisosDe(r)
	if err != nil {
		return web.Fail(err)
	}
	consulta := inquilino.Consulta[models.Venta](r)
	// Lo anulado se lista pero no se suma.
	suma := db.Table("ventas").
		SelectRaw("COUNT(*) cantidad, COALESCE(SUM(total), 0) total, COALESCE(SUM(ganancia), 0) ganancia").
		WhereNull("anulada_el")
	if empresa := models.CurrentUser(r).EmpresaID; empresa != nil {
		suma = suma.WhereEq("empresa_id", *empresa)
	}
	if desde != nil {
		consulta = consulta.Where("fecha", ">=", *desde+" 00:00:00")
		suma = suma.Where("fecha", ">=", *desde+" 00:00:00")
	}
	if hasta != nil {
		consulta = consulta.Where("fecha", "<=", *hasta+" 23:59:59")
		suma = suma.Where("fecha", "<=", *hasta+" 23:59:59")
	}
	if medio != nil {
		consulta = consulta.WhereEq("medio_pago_id", *medio)
		suma = suma.WhereEq("medio_pago_id", *medio)
	}
	if cliente != nil {
		consulta = consulta.WhereEq("cliente_id", *cliente)
		suma = suma.WhereEq("cliente_id", *cliente)
	}

	filasSuma, err := suma.Get[struct {
		Cantidad        int64
		Total, Ganancia float64
	}](r)
	if err != nil {
		return web.Fail(err)
	}
	resumen := totales{}
	if len(filasSuma) > 0 {
		resumen.Cantidad, resumen.Total = filasSuma[0].Cantidad, inventario.Redondear(filasSuma[0].Total, 2)
		if puede.Ganancias {
			ganancia := inventario.Redondear(filasSuma[0].Ganancia, 2)
			resumen.Ganancia = &ganancia
		}
	}

	pagina, err := consulta.With(detalle...).OrderByDesc("id").Paginate(r, r.Page(porPagina))
	if err != nil {
		return web.Fail(err)
	}
	var filas []salida
	for _, v := range pagina.Items() {
		notas, err := notasDe(r, &v)
		if err != nil {
			return web.Fail(err)
		}
		filas = append(filas, presentar(&v, notas, puede))
	}

	return respuesta.Pagina(pagina, filas, map[string]any{"resumen": resumen})
}

func Index(r *web.Request) *web.Response {
	filtro, err := respuesta.Filtros[Filtro](r)
	if err != nil {
		return web.Fail(err)
	}
	por := 20
	if filtro.PorPagina != nil {
		por = *filtro.PorPagina
	}

	return listar(r, filtro.Desde, filtro.Hasta, filtro.MedioPagoID, nil, por)
}

type FechaForm struct {
	Fecha string `json:"fecha"`
}

func (f *FechaForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Fecha, rule.Required, rule.DateFormat("2006-01-02")))
}

// DeCliente es lo que compró un cliente en un día, con el total de ese día.
func DeCliente(r *web.Request) *web.Response {
	contacto, err := inquilino.DeRuta[models.Contacto](r, "contacto")
	if err != nil {
		return web.Fail(err)
	}
	filtro, err := respuesta.Filtros[FechaForm](r)
	if err != nil {
		return web.Fail(err)
	}

	return listar(r, &filtro.Fecha, &filtro.Fecha, nil, &contacto.ID, 100)
}

func notasDe(r *web.Request, v *models.Venta) ([]models.Comprobante, error) {
	n := len(v.Comprobantes)
	if n == 0 {
		return nil, nil
	}

	return inquilino.Consulta[models.Comprobante](r).
		Select("id", "empresa_id", "afectado_id", "tipo_doc", "serie", "numero", "estado", "sunat_mensaje").
		WhereEq("afectado_id", v.Comprobantes[n-1].ID).WhereEq("tipo_doc", "07").OrderBy("id").
		Get[models.Comprobante](r)
}

func responder(r *web.Request, id int64) *web.Response {
	venta, err := inquilino.Buscar[models.Venta](r, id, detalle...)
	if err != nil {
		return web.Fail(err)
	}
	notas, err := notasDe(r, venta)
	if err != nil {
		return web.Fail(err)
	}
	puede, err := productos.PermisosDe(r)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(presentar(venta, notas, puede))
}

func Show(r *web.Request) *web.Response {
	venta, err := inquilino.DeRuta[models.Venta](r, "venta")
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, venta.ID)
}

func responderCotizacion(r *web.Request, c *ventas.Cotizacion, correccion bool) *web.Response {
	usuario := models.CurrentUser(r)
	ganancias, err := acceso.Puede(r, usuario, "ganancias.ver")
	if err != nil {
		return web.Fail(err)
	}
	costos, err := acceso.Puede(r, usuario, "ganancias.ver", "compras.crear")
	if err != nil {
		return web.Fail(err)
	}
	s := presentarCotizacion(c, ganancias, costos)
	if correccion {
		s.DelTurno = &c.DelTurno
	}

	return respuesta.Data(s)
}

// Cotizar calcula una venta sin guardarla.
func Cotizar(r *web.Request) *web.Response {
	form, err := r.Validate[CotizarForm]()
	if err != nil {
		return web.Fail(err)
	}
	c, err := ventas.Cotizar(r, models.CurrentUser(r), lineas(form.Lineas), form.Descuento.descuento())
	if err != nil {
		return web.Fail(err)
	}

	return responderCotizacion(r, c, false)
}

// Store responde 201 si se cobró y 200 si la referencia ya existía.
func Store(r *web.Request) *web.Response {
	form, err := r.Validate[NuevaForm]()
	if err != nil {
		return web.Fail(err)
	}
	pago := PagoForm{form.MedioPagoID, form.Recibido, form.Cliente, form.ClienteID}
	nueva := ventas.Nueva{Lineas: lineas(form.Lineas), Descuento: form.Descuento.descuento(), Pago: pago.pago()}
	if form.ReferenciaExterna != nil {
		nueva.Referencia = *form.ReferenciaExterna
	}
	nueva.Comprobante = form.Comprobante.pedido()

	id, creada, err := ventas.Registrar(r, models.CurrentUser(r), nueva)
	if err != nil {
		return web.Fail(err)
	}
	if creada {
		return responder(r, id).WithStatus(http.StatusCreated)
	}

	return responder(r, id)
}

// EmitirComprobante saca la boleta o factura de una venta que quedó como nota
// de venta.
func EmitirComprobante(r *web.Request) *web.Response {
	venta, err := inquilino.DeRuta[models.Venta](r, "venta")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[EmitirForm]()
	if err != nil {
		return web.Fail(err)
	}
	if err := comprobantes.EmitirDeVenta(r, models.CurrentUser(r), venta, *form.Comprobante.pedido()); err != nil {
		return web.Fail(err)
	}

	return responder(r, venta.ID)
}

// CotizarCorreccion muestra cómo quedaría la venta corregida.
func CotizarCorreccion(r *web.Request) *web.Response {
	venta, err := inquilino.DeRuta[models.Venta](r, "venta")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[CotizarCorreccionForm]()
	if err != nil {
		return web.Fail(err)
	}
	c, err := ventas.CotizarCorreccion(r, models.CurrentUser(r), venta, lineas(form.Lineas))
	if err != nil {
		return web.Fail(err)
	}

	return responderCotizacion(r, c, true)
}

func Update(r *web.Request) *web.Response {
	venta, err := inquilino.DeRuta[models.Venta](r, "venta")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[EditarForm]()
	if err != nil {
		return web.Fail(err)
	}
	pago := PagoForm{form.MedioPagoID, form.Recibido, form.Cliente, form.ClienteID}
	c := ventas.Correccion{
		Lineas: lineas(form.Lineas), Pago: pago.pago(), MoverCaja: form.MoverCaja == nil || *form.MoverCaja,
	}
	if form.ReferenciaExterna != nil {
		c.Referencia = *form.ReferenciaExterna
	}
	if err := ventas.Editar(r, models.CurrentUser(r), venta.ID, c); err != nil {
		return web.Fail(err)
	}

	return responder(r, venta.ID)
}

func Anular(r *web.Request) *web.Response {
	venta, err := inquilino.DeRuta[models.Venta](r, "venta")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[AnularForm]()
	if err != nil {
		return web.Fail(err)
	}
	if err := ventas.Anular(r, models.CurrentUser(r), venta.ID, form.Motivo); err != nil {
		return web.Fail(err)
	}

	return responder(r, venta.ID)
}
