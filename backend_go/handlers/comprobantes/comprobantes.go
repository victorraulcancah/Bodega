// Package comprobantes atiende las boletas, facturas y notas y los datos de
// SUNAT de cada bodega.
package comprobantes

import (
	"encoding/base64"
	"fmt"
	"net/http"
	"strings"

	"go.laravel.com/date"
	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/comprobantes"
	"app/facturacion"
	"app/falla"
	"app/inquilino"
	"app/models"
	"app/respuesta"
)

type cliente struct {
	TipoDoc   string  `json:"tipo_doc"`
	NumDoc    string  `json:"num_doc"`
	Nombre    string  `json:"nombre"`
	Direccion *string `json:"direccion"`
}

type totales struct {
	Gravadas   float64 `json:"gravadas"`
	Exoneradas float64 `json:"exoneradas"`
	Inafectas  float64 `json:"inafectas"`
	Gratuitas  float64 `json:"gratuitas"`
	Igv        float64 `json:"igv"`
	Total      float64 `json:"total"`
}

type afectado struct {
	ID                int64   `json:"id"`
	NumeroCompleto    string  `json:"numero_completo"`
	MotivoCodigo      *string `json:"motivo_codigo"`
	MotivoDescripcion *string `json:"motivo_descripcion"`
}

type linea struct {
	Codigo        *string  `json:"codigo"`
	Descripcion   string   `json:"descripcion"`
	Unidad        string   `json:"unidad"`
	Cantidad      float64  `json:"cantidad"`
	Precio        float64  `json:"precio"`
	ValorGratuito *float64 `json:"valor_gratuito"`
	Afectacion    string   `json:"afectacion"`
	Igv           float64  `json:"igv"`
	Total         float64  `json:"total"`
}

type sunat struct {
	Estado    string   `json:"estado"`
	Codigo    *string  `json:"codigo"`
	Mensaje   *string  `json:"mensaje"`
	Notas     []string `json:"notas"`
	EnviadoEl *string  `json:"enviado_el"`
}

type archivos struct {
	Ticket string  `json:"ticket"`
	A4     string  `json:"a4"`
	Xml    string  `json:"xml"`
	Cdr    *string `json:"cdr"`
}

type comprobante struct {
	ID             int64                `json:"id"`
	VentaID        *int64               `json:"venta_id"`
	Tipo           string               `json:"tipo"`
	TipoDoc        string               `json:"tipo_doc"`
	Serie          string               `json:"serie"`
	Numero         int64                `json:"numero"`
	NumeroCompleto string               `json:"numero_completo"`
	Entorno        string               `json:"entorno"`
	FechaEmision   string               `json:"fecha_emision"`
	Moneda         string               `json:"moneda"`
	Cliente        cliente              `json:"cliente"`
	Totales        totales              `json:"totales"`
	FormaPago      string               `json:"forma_pago"`
	Cuotas         *[]facturacion.Cuota `json:"cuotas"`
	Afectado       *afectado            `json:"afectado"`
	Detalles       *[]linea             `json:"detalles,omitempty"`
	Sunat          sunat                `json:"sunat"`
	Hash           **string             `json:"hash,omitempty"`
	QR             *string              `json:"qr,omitempty"`
	Archivos       *archivos            `json:"archivos,omitempty"`
}

// Lo que va en el listado: sin el XML ni el CDR.
func fila(c models.Comprobante) comprobante {
	p := comprobante{
		ID: c.ID, VentaID: c.VentaID, Tipo: facturacion.ClaveDeTipo[c.TipoDoc], TipoDoc: c.TipoDoc,
		Serie: c.Serie, Numero: c.Numero, NumeroCompleto: c.NumeroCompleto(), Entorno: c.Entorno,
		FechaEmision: c.FechaEmision.Format(respuesta.FechaHora), Moneda: c.Moneda,
		Cliente:   cliente{c.ClienteTipoDoc, c.ClienteNumDoc, c.ClienteNombre, c.ClienteDireccion},
		Totales:   totales{c.OpGravadas, c.OpExoneradas, c.OpInafectas, c.OpGratuitas, c.Igv, c.Total},
		FormaPago: c.FormaPago,
		Sunat: sunat{
			Estado: c.Estado, Codigo: c.SunatCodigo, Mensaje: c.SunatMensaje, Notas: []string{},
			EnviadoEl: iso(c.EnviadoAt),
		},
	}
	if c.Cuotas != nil {
		p.Cuotas = &c.Cuotas.V
	}
	if c.SunatNotas != nil && c.SunatNotas.V != nil {
		p.Sunat.Notas = c.SunatNotas.V
	}
	var corregido *afectado
	if c.Afectado != nil {
		corregido = &afectado{c.Afectado.ID, c.Afectado.NumeroCompleto(), c.MotivoCodigo, c.MotivoDescripcion}
	}
	p.Afectado = corregido

	return p
}

// Con sus líneas, el QR y los archivos.
func detalle(r *web.Request, id int64) (comprobante, error) {
	c, err := inquilino.Buscar[models.Comprobante](r, id, "detalles", "afectado")
	if err != nil {
		return comprobante{}, err
	}
	empresa, err := model.Query[models.Empresa]().Find(r, c.EmpresaID)
	if err != nil {
		return comprobante{}, err
	}
	p := fila(*c)
	lineas := make([]linea, len(c.Detalles))
	for i, d := range c.Detalles {
		lineas[i] = linea{
			d.Codigo, d.Descripcion, d.Unidad, d.Cantidad, d.PrecioUnitario, d.ValorGratuito,
			d.Afectacion, d.Igv, d.Total,
		}
	}
	p.Detalles, p.Hash = &lineas, &c.Hash
	qr := facturacion.QR(comprobantes.Documento(c, nil, nil), texto(empresa.Ruc), texto(c.Hash))
	p.QR = &qr
	ruta := fmt.Sprintf("/api/comprobantes/%d", c.ID)
	p.Archivos = &archivos{Ticket: ruta + "/pdf?formato=ticket", A4: ruta + "/pdf?formato=a4", Xml: ruta + "/xml"}
	if c.Cdr != nil {
		cdr := ruta + "/cdr"
		p.Archivos.Cdr = &cdr
	}

	return p, nil
}

func responder(r *web.Request, id int64) *web.Response {
	c, err := detalle(r, id)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(c)
}

type catalogo struct {
	comprobantes.Situacion
	MotivosCredito          map[string]string `json:"motivos_credito"`
	MotivosDebito           map[string]string `json:"motivos_debito"`
	BoletaExigeClienteDesde int               `json:"boleta_exige_cliente_desde"`
}

func Catalogos(r *web.Request) *web.Response {
	empresa, err := empresaDe(r)
	if err != nil {
		return web.Fail(err)
	}
	s, err := comprobantes.DeEmpresa(r, empresa)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(catalogo{s, facturacion.MotivosCredito, facturacion.MotivosDebito, facturacion.BoletaExigeClienteDesde})
}

// Filtro son los del listado.
type Filtro struct {
	Tipo      *string `json:"tipo"`
	Estado    *string `json:"estado"`
	Desde     *string `json:"desde"`
	Hasta     *string `json:"hasta"`
	Buscar    *string `json:"buscar"`
	PorPagina *int    `json:"por_pagina"`
}

func (f *Filtro) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Tipo, rule.In("factura", "boleta", "nota_credito", "nota_debito")),
		rule.Field(&f.Estado, rule.In(facturacion.Pendiente, facturacion.Aceptado, facturacion.Observado,
			facturacion.Rechazado, facturacion.ConError)),
		rule.Field(&f.Desde, rule.DateFormat("2006-01-02")),
		rule.Field(&f.Hasta, rule.DateFormat("2006-01-02")),
		rule.Field(&f.Buscar, rule.Max(100)),
		rule.Field(&f.PorPagina, rule.Between(1, 100)).Label("por pagina"),
	)
}

func Index(r *web.Request) *web.Response {
	f, err := respuesta.Filtros[Filtro](r)
	if err != nil {
		return web.Fail(err)
	}
	// With va antes que Select, que devuelve la consulta sin modelo.
	q := inquilino.Consulta[models.Comprobante](r).With("afectado")
	if tipo, ok := facturacion.TipoPorClave[texto(f.Tipo)]; ok {
		q = q.WhereEq("tipo_doc", tipo)
	}
	if estado := texto(f.Estado); estado != "" {
		q = q.WhereEq("estado", estado)
	}
	if dia := texto(f.Desde); dia != "" {
		q = q.Where("fecha_emision", ">=", dia+" 00:00:00")
	}
	if dia := texto(f.Hasta); dia != "" {
		q = q.Where("fecha_emision", "<=", dia+" 23:59:59")
	}
	if buscado := strings.TrimSpace(texto(f.Buscar)); buscado != "" {
		como := "%" + buscado + "%"
		q = q.WhereGroup(func(w *model.Builder[models.Comprobante]) *model.Builder[models.Comprobante] {
			return w.Where("cliente_nombre", "like", como).OrWhere("cliente_num_doc", "like", como).
				OrWhereRaw("CONCAT(serie, '-', numero) like ?", como)
		})
	}
	por := 20
	if f.PorPagina != nil {
		por = *f.PorPagina
	}
	pagina, err := q.OrderByDesc("id").Paginate(r, r.Page(por))
	if err != nil {
		return web.Fail(err)
	}
	filas := make([]comprobante, len(pagina.Items()))
	for i, c := range pagina.Items() {
		filas[i] = fila(c)
	}

	return respuesta.Pagina(pagina, filas, nil)
}

func delaRuta(r *web.Request) (*models.Comprobante, error) {
	return inquilino.DeRuta[models.Comprobante](r, "comprobante")
}

func Show(r *web.Request) *web.Response {
	c, err := delaRuta(r)
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, c.ID)
}

type ClienteForm struct {
	TipoDoc   *string `json:"tipo_doc"`
	NumDoc    *string `json:"num_doc"`
	Nombre    *string `json:"nombre"`
	Direccion *string `json:"direccion"`
}

func (f *ClienteForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.TipoDoc, rule.In("0", "1", "4", "6", "7")).Label("cliente.tipo doc"),
		rule.Field(&f.NumDoc, rule.Max(15)).Label("cliente.num doc"),
		rule.Field(&f.Nombre, rule.Max(150)).Label("cliente.nombre"),
		rule.Field(&f.Direccion, rule.Max(255)).Label("cliente.direccion"),
	)
}

type CuotaForm struct {
	Fecha string   `json:"fecha"`
	Monto *float64 `json:"monto"`
}

func (f *CuotaForm) Rules(r *web.Request) (validation.Rules, error) {
	return validation.For(f,
		rule.Field(&f.Fecha, rule.Required, rule.DateFormat("2006-01-02"), rule.AfterOrEqual(date.Today(r))),
		rule.Field(&f.Monto, rule.Required, rule.Min(0.01)),
	), nil
}

// DetalleForm es una línea escrita a mano.
type DetalleForm struct {
	Codigo        *string  `json:"codigo"`
	Descripcion   string   `json:"descripcion"`
	Unidad        *string  `json:"unidad"`
	Cantidad      *float64 `json:"cantidad"`
	TipoIgv       *string  `json:"tipo_igv"`
	Afectacion    *string  `json:"afectacion"`
	Precio        *float64 `json:"precio"`
	ValorGratuito *float64 `json:"valor_gratuito"`
}

func (f *DetalleForm) Rules() validation.Rules {
	// El precio (o el valor referencial) depende de si la línea es gratuita.
	gratuita := facturacion.Gratuitas[texto(f.Afectacion)]
	afectaciones := []string{"10", "20", "30"}
	for codigo := range facturacion.Gratuitas {
		afectaciones = append(afectaciones, codigo)
	}
	importe := func(aviso string) []validation.Rule {
		return []validation.Rule{
			rule.Message(rule.Required, aviso),
			rule.Message(rule.Min(0.000001), aviso),
			rule.Message(rule.Max(9999999.0), aviso),
		}
	}

	return validation.For(f,
		rule.Field(&f.Codigo, rule.Max(30)),
		rule.Field(&f.Descripcion, rule.Required, rule.Max(250)),
		rule.Field(&f.Unidad, rule.Max(5), rule.AlphaNum),
		rule.Field(&f.Cantidad, rule.Required, rule.Min(0.001), rule.Max(999999.0)),
		rule.Field(&f.TipoIgv, rule.In("gravado", "exonerado", "inafecto")),
		rule.Field(&f.Afectacion, rule.In(afectaciones...)),
		rule.Field(&f.Precio, rule.When(!gratuita, importe("Cada ítem necesita un precio mayor que cero.")...)),
		rule.Field(&f.ValorGratuito, rule.When(gratuita,
			importe("Los ítems gratuitos necesitan su valor referencial (valor_gratuito).")...)),
	)
}

func items(detalles []DetalleForm) []facturacion.Item {
	if detalles == nil {
		return nil
	}
	lista := make([]facturacion.Item, len(detalles))
	for i, d := range detalles {
		lista[i] = facturacion.Item{
			Codigo: d.Codigo, Descripcion: d.Descripcion, Unidad: texto(d.Unidad), Cantidad: numero(d.Cantidad),
			Precio: numero(d.Precio), ValorGratuito: numero(d.ValorGratuito), TipoIgv: texto(d.TipoIgv),
			Afectacion: texto(d.Afectacion),
		}
	}

	return lista
}

type EmitirForm struct {
	Tipo              string        `json:"tipo"`
	Serie             *string       `json:"serie"`
	ReferenciaExterna *string       `json:"referencia_externa"`
	FechaEmision      *string       `json:"fecha_emision"`
	Moneda            *string       `json:"moneda"`
	Cliente           *ClienteForm  `json:"cliente"`
	FormaPago         *string       `json:"forma_pago"`
	Cuotas            []CuotaForm   `json:"cuotas"`
	Detalles          []DetalleForm `json:"detalles"`
}

func (f *EmitirForm) Rules(r *web.Request) (validation.Rules, error) {
	return validation.For(f,
		rule.Field(&f.Tipo, rule.Required, rule.In("factura", "boleta")),
		rule.Field(&f.Serie, rule.Size(4)),
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
		rule.Field(&f.FechaEmision, rule.DateFormat("2006-01-02"), noFutura(r)),
		rule.Field(&f.Moneda, rule.In("PEN", "USD")),
		rule.Field(&f.FormaPago, rule.In("contado", "credito")),
		rule.Field(&f.Cuotas, rule.When(texto(f.FormaPago) == "credito", rule.Required), rule.Max(36)),
		rule.Field(&f.Detalles, rule.Required, rule.Max(200)).Label("detalle"),
	), nil
}

func noFutura(r *web.Request) validation.Rule {
	return rule.Message(rule.BeforeOrEqual(date.Today(r)), "El campo fecha emision no puede ser posterior a hoy.")
}

// Store responde 201 si se emitió y 200 si la referencia ya existía.
func Store(r *web.Request) *web.Response {
	form, err := r.Validate[EmitirForm]()
	if err != nil {
		return web.Fail(err)
	}
	p := comprobantes.Pedido{
		Tipo: form.Tipo, Serie: texto(form.Serie), ReferenciaExterna: texto(form.ReferenciaExterna),
		FechaEmision: texto(form.FechaEmision), Moneda: texto(form.Moneda), FormaPago: texto(form.FormaPago),
		Detalles: items(form.Detalles),
	}
	if c := form.Cliente; c != nil {
		p.Cliente = comprobantes.Cliente{
			TipoDoc: texto(c.TipoDoc), NumDoc: texto(c.NumDoc), Nombre: texto(c.Nombre), Direccion: texto(c.Direccion),
		}
	}
	for _, c := range form.Cuotas {
		p.Cuotas = append(p.Cuotas, facturacion.Cuota{Fecha: c.Fecha, Monto: numero(c.Monto)})
	}

	return emitido(r)(comprobantes.Emitir(r, models.CurrentUser(r), p))
}

type NotaForm struct {
	Tipo              string        `json:"tipo"`
	ComprobanteID     *int64        `json:"comprobante_id"`
	MotivoCodigo      string        `json:"motivo_codigo"`
	MotivoDescripcion *string       `json:"motivo_descripcion"`
	Serie             *string       `json:"serie"`
	ReferenciaExterna *string       `json:"referencia_externa"`
	FechaEmision      *string       `json:"fecha_emision"`
	Detalles          []DetalleForm `json:"detalles"`
}

func (f *NotaForm) Rules(r *web.Request) (validation.Rules, error) {
	return validation.For(f,
		rule.Field(&f.Tipo, rule.Required, rule.In("nota_credito", "nota_debito")),
		rule.Field(&f.ComprobanteID, rule.Required).Label("comprobante id"),
		rule.Field(&f.MotivoCodigo, rule.Required, rule.Size(2)),
		rule.Field(&f.MotivoDescripcion, rule.Max(250)),
		rule.Field(&f.Serie, rule.Size(4)),
		rule.Field(&f.ReferenciaExterna, rule.Max(64)).Label("referencia"),
		rule.Field(&f.FechaEmision, rule.DateFormat("2006-01-02"), noFutura(r)),
		// Se puede omitir en una anulación o devolución total.
		rule.Field(&f.Detalles, rule.Max(200)).Label("detalle"),
	), nil
}

func StoreNota(r *web.Request) *web.Response {
	form, err := r.Validate[NotaForm]()
	if err != nil {
		return web.Fail(err)
	}
	if form.Detalles != nil && len(form.Detalles) == 0 {
		return web.Fail(falla.Campo("detalles", "El campo detalle debe tener al menos 1 elementos."))
	}

	return emitido(r)(comprobantes.EmitirNota(r, models.CurrentUser(r), comprobantes.Pedido{
		Tipo: form.Tipo, ComprobanteID: *form.ComprobanteID, MotivoCodigo: form.MotivoCodigo,
		MotivoDescripcion: texto(form.MotivoDescripcion), Serie: texto(form.Serie),
		ReferenciaExterna: texto(form.ReferenciaExterna), FechaEmision: texto(form.FechaEmision),
		Detalles: items(form.Detalles),
	}))
}

func emitido(r *web.Request) func(int64, bool, error) *web.Response {
	return func(id int64, creado bool, err error) *web.Response {
		if err != nil {
			return web.Fail(err)
		}
		if creado {
			return responder(r, id).WithStatus(http.StatusCreated)
		}

		return responder(r, id)
	}
}

func Enviar(r *web.Request) *web.Response {
	c, err := delaRuta(r)
	if err != nil {
		return web.Fail(err)
	}
	if err := comprobantes.Enviar(r, c.ID); err != nil {
		return web.Fail(err)
	}

	return responder(r, c.ID)
}

// Archivo se ve en el navegador, no se descarga.
func Archivo(contenido []byte, tipo, nombre string) *web.Response {
	return web.HTML(string(contenido)).
		WithHeader("Content-Type", tipo).
		WithHeader("Content-Disposition", `inline; filename="`+nombre+`"`)
}

func Xml(r *web.Request) *web.Response {
	c, err := delaRuta(r)
	if err != nil {
		return web.Fail(err)
	}

	return Archivo([]byte(texto(c.Xml)), "application/xml", texto(c.NombreArchivo)+".xml")
}

func Cdr(r *web.Request) *web.Response {
	c, err := delaRuta(r)
	if err != nil {
		return web.Fail(err)
	}
	if c.Cdr == nil {
		return web.Fail(&falla.Falla{Estado: http.StatusNotFound, Mensaje: "SUNAT todavía no ha entregado la constancia."})
	}
	zip, err := base64.StdEncoding.DecodeString(*c.Cdr)
	if err != nil {
		return web.Fail(err)
	}

	return Archivo(zip, "application/zip", "R-"+texto(c.NombreArchivo)+".zip")
}

func numero(v *float64) float64 {
	if v == nil {
		return 0
	}

	return *v
}
