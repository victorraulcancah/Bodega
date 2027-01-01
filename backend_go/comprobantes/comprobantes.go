// Package comprobantes numera, firma, guarda y envía a SUNAT las boletas,
// facturas y notas.
package comprobantes

import (
	"context"
	"database/sql"
	"encoding/base64"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"regexp"
	"slices"
	"strings"
	"time"

	"go.laravel.com/cache"
	"go.laravel.com/date"
	"go.laravel.com/db"
	"go.laravel.com/model"

	"app/acceso"
	"app/avisos"
	"app/facturacion"
	"app/falla"
	"app/inquilino"
	"app/inventario"
	"app/models"
	"app/plan"
)

// Cliente es a nombre de quién sale.
type Cliente struct {
	TipoDoc, NumDoc, Nombre, Direccion string
}

// Pedido es lo que se pide al emitir una factura, boleta o nota.
type Pedido struct {
	Tipo              string // factura, boleta, nota_credito o nota_debito
	Serie             string
	ReferenciaExterna string
	FechaEmision      string
	Moneda            string
	Cliente           Cliente
	FormaPago         string
	Cuotas            []facturacion.Cuota
	Detalles          []facturacion.Item // nil en una nota: repite el original
	ComprobanteID     int64
	MotivoCodigo      string
	MotivoDescripcion string
}

// DeVenta es la boleta o factura que se pide para una venta.
type DeVenta struct {
	Tipo    string
	Cliente Cliente
	Vence   string
}

// Lo que ya viene armado para guardar.
type cabecera struct {
	Cliente
	facturacion.Totales
	moneda, formaPago string
	cuotas            []facturacion.Cuota
	ventaID           *int64
	afectado          *models.Comprobante
	motivoCodigo      string
	motivoDescripcion string
}

// Emitir registra una factura o boleta escrita a mano y la envía. Creado es
// falso si la referencia ya existía.
func Emitir(ctx context.Context, usuario *models.User, p Pedido) (id int64, creado bool, err error) {
	tipo := facturacion.TipoPorClave[p.Tipo]
	lineas, totales := facturacion.Calcular(p.Detalles)
	cliente, err := revisarCliente(tipo, p.Cliente, totales.Total)
	if err != nil {
		return 0, false, err
	}
	c := cabecera{Cliente: cliente, Totales: totales, moneda: p.Moneda, formaPago: "contado"}
	if p.FormaPago == "credito" {
		suma := 0.0
		for _, cuota := range p.Cuotas {
			suma += cuota.Monto
		}
		if len(p.Cuotas) == 0 || math.Abs(suma-totales.Total) > 0.009 {
			return 0, false, falla.Campo("cuotas", "Las cuotas deben sumar el total del comprobante.")
		}
		c.formaPago, c.cuotas = "credito", p.Cuotas
	}

	comprobante, creado, err := registrar(ctx, usuario, tipo, p, c, lineas)
	if err != nil {
		return 0, false, err
	}

	return entregar(ctx, comprobante, creado)
}

// EmitirNota corrige una factura o boleta aceptada.
func EmitirNota(ctx context.Context, usuario *models.User, p Pedido) (id int64, creado bool, err error) {
	// Si la app reintenta, se devuelve la nota ya creada antes de revisar saldos.
	if previo, err := yaEmitido(ctx, usuario, p.ReferenciaExterna); err != nil || previo != nil {
		return idDe(previo), false, err
	}

	tipo := facturacion.TipoPorClave[p.Tipo]
	afectado, err := comprobanteAfectado(ctx, p.ComprobanteID)
	if err != nil {
		return 0, false, err
	}
	motivos := facturacion.MotivosDebito
	if tipo == facturacion.NotaCredito {
		motivos = facturacion.MotivosCredito
	}
	motivo, ok := motivos[p.MotivoCodigo]
	if !ok {
		return 0, false, falla.Campo("motivo_codigo", "El motivo no es válido para este tipo de nota.")
	}
	// Sin detalle: la nota de crédito repite todo el comprobante.
	items := p.Detalles
	if items == nil {
		if tipo != facturacion.NotaCredito || !slices.Contains([]string{"01", "02", "06"}, p.MotivoCodigo) {
			return 0, false, falla.Campo("detalles", "Indica el detalle de la nota.")
		}
		items = itemsDe(afectado)
	}
	lineas, totales := facturacion.Calcular(items)
	if p.MotivoDescripcion != "" {
		motivo = p.MotivoDescripcion
	}

	var nota *models.Comprobante
	err = db.Transaction(ctx, func(ctx context.Context) error {
		if tipo == facturacion.NotaCredito {
			// Bloquea el original para que dos notas a la vez no superen su importe.
			if _, err := inquilino.Consulta[models.Comprobante](ctx).LockForUpdate().
				Find(ctx, afectado.ID); err != nil {
				return err
			}
			acreditado, err := totalAcreditado(ctx, afectado.ID)
			if err != nil {
				return err
			}
			if saldo := inventario.Redondear(afectado.Total-acreditado, 2); inventario.Redondear(totales.Total, 2) > saldo {
				return falla.Campo("detalles", "La nota supera el saldo del comprobante ("+
					afectado.Moneda+" "+inventario.Soles(saldo)+").")
			}
		}
		nota, creado, err = registrar(ctx, usuario, tipo, p, cabecera{
			Cliente: clienteDe(afectado), Totales: totales, moneda: afectado.Moneda, formaPago: "contado",
			afectado: afectado, motivoCodigo: p.MotivoCodigo, motivoDescripcion: motivo,
		}, lineas)

		return err
	})
	if err != nil {
		return 0, false, err
	}

	// SUNAT se llama con la nota ya guardada, sin mantener bloqueos abiertos.
	return entregar(ctx, nota, creado)
}

// Envía lo recién creado; un reintento de la app devuelve lo que ya había.
func entregar(ctx context.Context, c *models.Comprobante, creado bool) (int64, bool, error) {
	if !creado {
		return c.ID, false, nil
	}

	return c.ID, true, Enviar(ctx, c.ID)
}

// Enviar manda a SUNAT un comprobante pendiente o que falló.
func Enviar(ctx context.Context, id int64) error {
	candado := cache.Lock(fmt.Sprintf("sunat:comprobante:%d", id), 2*time.Minute)
	libre, err := candado.Acquire(ctx)
	if err != nil {
		return err
	}
	if !libre {
		return falla.Campo("estado", "Este comprobante se está enviando en este momento.")
	}
	defer candado.Release(context.WithoutCancel(ctx))

	c, err := inquilino.Buscar[models.Comprobante](ctx, id)
	if err != nil {
		return err
	}
	if c.Estado != facturacion.Pendiente && c.Estado != facturacion.ConError {
		return falla.Campo("estado", "El comprobante ya está "+c.Estado+": no se puede reenviar.")
	}
	config, err := configuracion(ctx, c.EmpresaID)
	if err != nil {
		return err
	}
	if config == nil {
		return falla.Campo("configuracion", "Primero configura tus datos de SUNAT.")
	}
	if config.Entorno != c.Entorno {
		return falla.Campo("configuracion", "El comprobante es de "+c.Entorno+" y tu configuración está en "+config.Entorno+".")
	}
	empresa, err := model.Query[models.Empresa]().Find(ctx, c.EmpresaID)
	if err != nil {
		return err
	}

	r := facturacion.Acceso{
		Produccion: config.Entorno == "produccion", RUC: texto(empresa.Ruc),
		Usuario: config.UsuarioSol.Value, Clave: config.ClaveSol.Value,
	}.Enviar(ctx, texto(c.NombreArchivo), texto(c.Xml))

	ahora := date.Now(ctx)
	notas := r.Notas
	if notas == nil {
		notas = []string{}
	}
	c.Estado, c.SunatCodigo, c.EnviadoAt = r.Estado, r.Codigo, &ahora
	c.SunatMensaje = opcional(r.Mensaje)
	c.SunatNotas = &db.JSON[[]string]{V: notas}
	c.Cdr = nil
	if r.CDR != nil {
		cdr := base64.StdEncoding.EncodeToString(r.CDR)
		c.Cdr = &cdr
	}
	if err := model.Save(ctx, c); err != nil {
		return err
	}
	avisos.Comprobante(ctx, c)

	return nil
}

// IntentarEnvio no deja que un fallo de SUNAT eche atrás lo ya guardado: queda
// pendiente para reintentar.
func IntentarEnvio(ctx context.Context, id int64) {
	if err := Enviar(ctx, id); err != nil {
		slog.ErrorContext(ctx, "No se pudo enviar el comprobante", "comprobante_id", id, "error", err)
	}
}

// RegistrarDeVenta guarda la boleta o factura de una venta, sin enviarla.
func RegistrarDeVenta(ctx context.Context, usuario *models.User, venta *models.Venta, p DeVenta) (*models.Comprobante, error) {
	tipo := facturacion.TipoPorClave[p.Tipo]
	movimientos, err := inquilino.Consulta[models.Movimiento](ctx).
		WhereEq("venta_id", venta.ID).WhereEq("tipo", models.MovVenta).WhereNull("reemplazado_el").
		OrderBy("id").Get(ctx)
	if err != nil {
		return nil, err
	}
	items := make([]facturacion.Item, 0, len(movimientos))
	for _, m := range movimientos {
		items = append(items, itemDeVenta(m))
	}
	lineas, totales := facturacion.Calcular(items)

	pedido := p.Cliente
	// El nombre de quien se lo llevó fiado ya sirve.
	if pedido.Nombre == "" {
		pedido.Nombre = texto(venta.Cliente)
	}
	cliente, err := revisarCliente(tipo, pedido, totales.Total)
	if err != nil {
		return nil, err
	}

	// SUNAT pide las cuotas en las facturas; a las boletas no se las exige.
	abonado, err := inquilino.Consulta[models.Abono](ctx).WhereEq("venta_id", venta.ID).WhereNull("anulado_el").
		Sum[float64](ctx, "monto")
	if err != nil {
		return nil, err
	}
	porPagar := inventario.Redondear(totales.Total-abonado, 2)
	c := cabecera{Cliente: cliente, Totales: totales, moneda: "PEN", formaPago: "contado", ventaID: &venta.ID}
	if tipo == facturacion.Factura && venta.MedioPagoTipo == models.Credito && porPagar > 0 {
		if p.Vence == "" {
			return nil, falla.Campo("comprobante.vence", "Indica cuándo pagará lo fiado.")
		}
		c.formaPago, c.cuotas = "credito", []facturacion.Cuota{{Fecha: p.Vence, Monto: porPagar}}
	}

	comprobante, _, err := registrar(ctx, usuario, tipo, Pedido{}, c, lineas)

	return comprobante, err
}

// EmitirDeVenta saca la boleta o factura de una venta ya cobrada.
func EmitirDeVenta(ctx context.Context, usuario *models.User, venta *models.Venta, p DeVenta) error {
	var comprobante *models.Comprobante
	nuevo := false
	err := db.Transaction(ctx, func(ctx context.Context) error {
		// Dos pedidos a la vez no sacan dos comprobantes de la misma venta.
		if _, err := inquilino.Consulta[models.Venta](ctx).LockForUpdate().Find(ctx, venta.ID); err != nil {
			return err
		}
		vigente, err := vigenteDeVenta(ctx, venta.ID)
		if err != nil {
			return err
		}
		if vigente == nil {
			nuevo = true
			comprobante, err = RegistrarDeVenta(ctx, usuario, venta, p)

			return err
		}
		if facturacion.ClaveDeTipo[vigente.TipoDoc] != p.Tipo {
			return falla.Campo("comprobante", "Esta venta ya tiene el comprobante "+vigente.NumeroCompleto()+".")
		}
		comprobante = vigente

		return nil
	})
	if err == nil && nuevo {
		IntentarEnvio(ctx, comprobante.ID)
	}

	return err
}

// RegistrarAnulacion crea la nota de crédito de una venta que se anula. Devuelve
// nil si no hace falta.
func RegistrarAnulacion(ctx context.Context, usuario *models.User, venta *models.Venta, motivo string) (*int64, error) {
	vigente, err := vigenteDeVenta(ctx, venta.ID)
	if err != nil || vigente == nil {
		return nil, err
	}
	// La nota solo vale sobre algo que SUNAT ya aceptó.
	if !vigente.Valido() {
		return nil, falla.Campo("comprobante", "Primero envía "+vigente.NumeroCompleto()+" a SUNAT: aún no está aceptado.")
	}
	puede, err := acceso.Puede(ctx, usuario, "comprobantes.emitir")
	if err != nil {
		return nil, err
	}
	if !puede {
		return nil, falla.Campo("comprobante", "La venta tiene comprobante: anularla necesita permiso para emitir notas.")
	}
	// Evita dos notas por el mismo importe.
	if _, err := inquilino.Consulta[models.Comprobante](ctx).LockForUpdate().Find(ctx, vigente.ID); err != nil {
		return nil, err
	}
	acreditado, err := totalAcreditado(ctx, vigente.ID)
	if err != nil || acreditado >= vigente.Total-0.001 {
		return nil, err
	}
	if acreditado > 0 {
		return nil, falla.Campo("comprobante", vigente.NumeroCompleto()+" ya tiene una nota de crédito parcial.")
	}
	completo, err := inquilino.Buscar[models.Comprobante](ctx, vigente.ID, "detalles")
	if err != nil {
		return nil, err
	}
	lineas, totales := facturacion.Calcular(itemsDe(completo))
	if r := []rune(motivo); len(r) > 250 {
		motivo = string(r[:250])
	}
	nota, _, err := registrar(ctx, usuario, facturacion.NotaCredito, Pedido{}, cabecera{
		Cliente: clienteDe(completo), Totales: totales, moneda: completo.Moneda, formaPago: "contado",
		afectado: completo, motivoCodigo: "01", motivoDescripcion: motivo,
	}, lineas)
	if err != nil {
		return nil, err
	}

	return &nota.ID, nil
}

// Situacion dice si la bodega puede emitir y por qué no.
type Situacion struct {
	Disponible bool    `json:"disponible"`
	Motivo     *string `json:"motivo"`
	Entorno    *string `json:"entorno"`
}

func DeEmpresa(ctx context.Context, empresa *models.Empresa) (Situacion, error) {
	config, err := configuracion(ctx, empresa.ID)
	if err != nil {
		return Situacion{}, err
	}
	s := Situacion{Disponible: true}
	if config != nil {
		s.Entorno = &config.Entorno
	}
	if motivo := impedimento(ctx, empresa, config); motivo != "" {
		s.Disponible, s.Motivo = false, &motivo
	}

	return s, nil
}

// Por qué la bodega no puede emitir, si es que no puede.
func impedimento(ctx context.Context, empresa *models.Empresa, config *models.ConfiguracionSunat) string {
	switch {
	case config == nil:
		return "Primero configura tus datos de SUNAT."
	case empresa.Ruc == nil:
		return "Tu empresa no tiene RUC registrado."
	case config.CertificadoVence.Before(date.Today(ctx)):
		return "Tu certificado digital venció. Sube uno nuevo."
	}

	return ""
}

func configuracion(ctx context.Context, empresa int64) (*models.ConfiguracionSunat, error) {
	return oNada(model.Query[models.ConfiguracionSunat]().WhereEq("empresa_id", empresa).First(ctx))
}

// Numera, firma y guarda en una sola transacción: si algo falla no se gasta el
// número. Creado es falso si la referencia ya existía.
func registrar(ctx context.Context, usuario *models.User, tipo string, p Pedido, c cabecera, lineas []facturacion.Linea) (*models.Comprobante, bool, error) {
	if previo, err := yaEmitido(ctx, usuario, p.ReferenciaExterna); err != nil || previo != nil {
		return previo, false, err
	}
	empresa, err := model.Query[models.Empresa]().Find(ctx, *usuario.EmpresaID)
	if err != nil {
		return nil, false, err
	}
	config, err := configuracion(ctx, empresa.ID)
	if err != nil {
		return nil, false, err
	}
	if motivo := impedimento(ctx, &empresa, config); motivo != "" {
		return nil, false, falla.Campo("configuracion", motivo)
	}
	// Las notas nunca se bloquean; las pruebas (beta) tampoco gastan el plan.
	if c.afectado == nil && config.Entorno == "produccion" {
		tope, err := plan.Tope(ctx, &empresa, "comprobantes_mes")
		if err != nil {
			return nil, false, err
		}
		if tope != "" {
			return nil, false, falla.Denegado("limite_plan", tope)
		}
	}
	if c.afectado != nil && c.afectado.Entorno != config.Entorno {
		return nil, false, falla.Campo("comprobante_id", "El comprobante pertenece a otro entorno de SUNAT.")
	}

	// El día lo elige el cliente; la hora es la del momento de emitir.
	ahora := date.Now(ctx).In(time.Local)
	fecha := ahora
	if p.FechaEmision != "" {
		dia, err := time.ParseInLocation(time.DateOnly, p.FechaEmision, time.Local)
		if err != nil {
			return nil, false, err
		}
		fecha = time.Date(dia.Year(), dia.Month(), dia.Day(), ahora.Hour(), ahora.Minute(), ahora.Second(), 0, time.Local)
	}

	var nuevo *models.Comprobante
	err = db.Transaction(ctx, func(ctx context.Context) error {
		prefijo := ""
		if c.afectado != nil {
			// La serie de una nota empieza como la del comprobante que modifica (F o B).
			prefijo = c.afectado.Serie[:1]
		}
		serie, err := tomarSiguiente(ctx, empresa.ID, config.Entorno, tipo, p.Serie, prefijo)
		if err != nil {
			return err
		}
		if serie == nil {
			return falla.Campo("serie", "No hay una serie registrada para este comprobante.")
		}

		moneda := c.moneda
		if moneda == "" {
			moneda = "PEN"
		}
		nuevo = &models.Comprobante{
			EmpresaID: empresa.ID, UsuarioID: &usuario.ID, VentaID: c.ventaID, Entorno: config.Entorno,
			TipoDoc: tipo, Serie: serie.Serie, Numero: serie.UltimoNumero, FechaEmision: fecha, Moneda: moneda,
			ClienteTipoDoc: c.TipoDoc, ClienteNumDoc: c.NumDoc, ClienteNombre: c.Nombre,
			ClienteDireccion: opcional(c.Direccion),
			OpGravadas:       c.OpGravadas, OpExoneradas: c.OpExoneradas, OpInafectas: c.OpInafectas,
			OpGratuitas: c.OpGratuitas, IgvGratuitas: c.IgvGratuitas, Igv: c.IGV, Total: c.Total,
			FormaPago: c.formaPago, ReferenciaExterna: opcional(p.ReferenciaExterna),
			Estado: facturacion.Pendiente,
		}
		if c.cuotas != nil {
			nuevo.Cuotas = &db.JSON[[]facturacion.Cuota]{V: c.cuotas}
		}
		if c.afectado != nil {
			nuevo.AfectadoID = &c.afectado.ID
			nuevo.MotivoCodigo, nuevo.MotivoDescripcion = &c.motivoCodigo, &c.motivoDescripcion
		}

		documento := Documento(nuevo, lineas, c.afectado)
		firmado, err := facturacion.Firmar(documento, Emisor(&empresa, config), config.Certificado.Value)
		if err != nil {
			return fmt.Errorf("no se pudo firmar el comprobante: %w", err)
		}
		archivo := texto(empresa.Ruc) + "-" + tipo + "-" + nuevo.NumeroCompleto()
		nuevo.Xml, nuevo.Hash, nuevo.NombreArchivo = &firmado.XML, &firmado.Resumen, &archivo
		if err := model.Create(ctx, nuevo); err != nil {
			return err
		}
		for _, l := range lineas {
			if err := model.Create(ctx, &models.ComprobanteDetalle{
				ComprobanteID: nuevo.ID, Codigo: l.Codigo, Descripcion: l.Descripcion, Unidad: l.Unidad,
				Cantidad: l.Cantidad, PrecioUnitario: l.PrecioUnitario, ValorUnitario: l.ValorUnitario,
				ValorGratuito: l.ValorGratuito, Afectacion: l.Afectacion, Base: l.Base, Igv: l.IGV, Total: l.Total,
			}); err != nil {
				return err
			}
		}

		return nil
	})
	// Dos reintentos a la vez con la misma referencia: gana el primero.
	if db.IsUniqueViolation(err) {
		if previo, e := yaEmitido(ctx, usuario, p.ReferenciaExterna); e == nil && previo != nil {
			return previo, false, nil
		}
	}
	if err != nil {
		return nil, false, err
	}

	return nuevo, true, nil
}

func tomarSiguiente(ctx context.Context, empresa int64, entorno, tipo, serie, prefijo string) (*models.Serie, error) {
	q := model.Query[models.Serie]().WhereEq("empresa_id", empresa).WhereEq("entorno", entorno).WhereEq("tipo_doc", tipo)
	if serie != "" {
		q = q.WhereEq("serie", serie)
	}
	if prefijo != "" {
		q = q.Where("serie", "like", prefijo+"%")
	}
	fila, err := oNada(q.OrderBy("id").LockForUpdate().First(ctx))
	if fila == nil {
		return nil, err
	}
	fila.UltimoNumero++

	return fila, model.Save(ctx, fila)
}

// Documento traduce lo guardado a lo que va en el XML y en el QR.
func Documento(c *models.Comprobante, lineas []facturacion.Linea, afectado *models.Comprobante) facturacion.Documento {
	d := facturacion.Documento{
		Referencia: facturacion.Referencia{Tipo: c.TipoDoc, Serie: c.Serie, Numero: c.Numero},
		Totales: facturacion.Totales{
			OpGravadas: c.OpGravadas, OpExoneradas: c.OpExoneradas, OpInafectas: c.OpInafectas,
			OpGratuitas: c.OpGratuitas, IgvGratuitas: c.IgvGratuitas, IGV: c.Igv, Total: c.Total,
		},
		FechaEmision: c.FechaEmision.In(time.Local), Moneda: c.Moneda, FormaPago: c.FormaPago,
		ClienteTipoDoc: c.ClienteTipoDoc, ClienteNumDoc: c.ClienteNumDoc, ClienteNombre: c.ClienteNombre,
		ClienteDireccion: texto(c.ClienteDireccion), MotivoCodigo: texto(c.MotivoCodigo),
		MotivoDescripcion: texto(c.MotivoDescripcion), Detalles: lineas,
	}
	if c.Cuotas != nil {
		d.Cuotas = c.Cuotas.V
	}
	if afectado != nil {
		d.Afectado = &facturacion.Referencia{Tipo: afectado.TipoDoc, Serie: afectado.Serie, Numero: afectado.Numero}
	}

	return d
}

// Emisor es la bodega como sale en sus documentos.
func Emisor(empresa *models.Empresa, c *models.ConfiguracionSunat) facturacion.Emisor {
	return facturacion.Emisor{
		RUC: texto(empresa.Ruc), RazonSocial: c.RazonSocial, NombreComercial: texto(c.NombreComercial),
		Direccion: c.Direccion, Departamento: c.Departamento, Provincia: c.Provincia, Distrito: c.Distrito,
		Ubigeo: c.Ubigeo,
	}
}

func yaEmitido(ctx context.Context, usuario *models.User, referencia string) (*models.Comprobante, error) {
	if strings.TrimSpace(referencia) == "" {
		return nil, nil
	}
	return oNada(model.Query[models.Comprobante]().WhereEq("empresa_id", *usuario.EmpresaID).
		WhereEq("referencia_externa", referencia).First(ctx))
}

// La rechazada por SUNAT no cuenta.
func vigenteDeVenta(ctx context.Context, venta int64) (*models.Comprobante, error) {
	return oNada(inquilino.Consulta[models.Comprobante](ctx).WhereEq("venta_id", venta).
		Where("estado", "<>", facturacion.Rechazado).OrderByDesc("id").First(ctx))
}

func totalAcreditado(ctx context.Context, afectado int64) (float64, error) {
	return inquilino.Consulta[models.Comprobante](ctx).WhereEq("afectado_id", afectado).
		WhereEq("tipo_doc", facturacion.NotaCredito).Where("estado", "<>", facturacion.Rechazado).Sum[float64](ctx, "total")
}

func comprobanteAfectado(ctx context.Context, id int64) (*models.Comprobante, error) {
	c, err := inquilino.Consulta[models.Comprobante](ctx).With("detalles").Find(ctx, id)
	if errors.Is(err, sql.ErrNoRows) || (err == nil && facturacion.EsNota(c.TipoDoc)) {
		return nil, falla.Campo("comprobante_id", "No se encontró esa factura o boleta.")
	}
	if err != nil {
		return nil, err
	}
	if !c.Valido() {
		return nil, falla.Campo("comprobante_id", "Solo se pueden emitir notas sobre comprobantes aceptados por SUNAT.")
	}

	return &c, nil
}

func itemsDe(c *models.Comprobante) []facturacion.Item {
	items := make([]facturacion.Item, 0, len(c.Detalles))
	for _, d := range c.Detalles {
		item := facturacion.Item{
			Codigo: d.Codigo, Descripcion: d.Descripcion, Unidad: d.Unidad, Cantidad: d.Cantidad,
			Precio: d.PrecioUnitario, Afectacion: d.Afectacion,
		}
		if d.ValorGratuito != nil {
			item.ValorGratuito = *d.ValorGratuito
		}
		items = append(items, item)
	}

	return items
}

// Una línea cobrada, tal como se declara: el precio sale de lo que se pagó.
func itemDeVenta(m models.Movimiento) facturacion.Item {
	descripcion := m.ProductoNombre
	if !m.Suelto && m.PresentacionNombre != "Unidad" {
		descripcion += " - " + m.PresentacionNombre
	}
	item := facturacion.Item{
		Descripcion: descripcion, Unidad: texto(m.CodigoSunat), Cantidad: m.Cantidad,
		// Con descuento, lo que se declara es lo que se cobra.
		Precio: m.Importe / m.Cantidad, TipoIgv: texto(m.TipoIgv),
	}
	if !m.Regalo {
		return item
	}

	// Lo regalado se declara como operación gratuita (bonificación), con su
	// valor referencial sin IGV.
	item.Descripcion += " (bonificación)"
	unitario := m.Descuento / m.Cantidad
	switch item.TipoIgv {
	case "exonerado":
		item.Afectacion, item.ValorGratuito = "21", unitario
	case "inafecto":
		item.Afectacion, item.ValorGratuito = "31", unitario
	default:
		item.Afectacion, item.ValorGratuito = "15", facturacion.Redondear(unitario/(1+facturacion.TasaIGV), 10)
	}

	return item
}

var (
	ochoDigitos = regexp.MustCompile(`^\d{8}$`)
	onceDigitos = regexp.MustCompile(`^\d{11}$`)
)

func revisarCliente(tipo string, c Cliente, total float64) (Cliente, error) {
	numero := strings.TrimSpace(c.NumDoc)
	tipoDoc := c.TipoDoc
	if tipoDoc == "" {
		// Si no se indica, se deduce por el largo.
		switch len(numero) {
		case 0, 8:
			tipoDoc = "1"
		case 11:
			tipoDoc = "6"
		default:
			tipoDoc = "4"
		}
	}
	identificado := numero != "" && numero != "00000000"
	nombre := strings.TrimSpace(c.Nombre)

	if tipo == facturacion.Factura {
		if tipoDoc != "6" || !onceDigitos.MatchString(numero) || nombre == "" {
			return c, falla.Campo("cliente.num_doc", "La factura necesita el RUC (11 dígitos) y la razón social del cliente.")
		}
	} else if total >= facturacion.BoletaExigeClienteDesde && (!identificado || nombre == "") {
		return c, falla.Campo("cliente.num_doc", fmt.Sprintf("Desde S/ %d la boleta debe identificar al cliente.", facturacion.BoletaExigeClienteDesde))
	}
	if tipoDoc == "1" && numero != "" && !ochoDigitos.MatchString(numero) {
		return c, falla.Campo("cliente.num_doc", "El DNI debe tener 8 dígitos.")
	}
	if numero == "" {
		numero = "00000000"
	}
	if nombre == "" {
		nombre = "CLIENTES VARIOS"
	}

	return Cliente{tipoDoc, numero, nombre, c.Direccion}, nil
}

func clienteDe(c *models.Comprobante) Cliente {
	return Cliente{c.ClienteTipoDoc, c.ClienteNumDoc, c.ClienteNombre, texto(c.ClienteDireccion)}
}

func idDe(c *models.Comprobante) int64 {
	if c == nil {
		return 0
	}

	return c.ID
}

func texto(v *string) string {
	if v == nil {
		return ""
	}

	return *v
}

func opcional(v string) *string {
	if strings.TrimSpace(v) == "" {
		return nil
	}

	return &v
}

// Sin fila no es un error: nil.
func oNada[T any](fila T, err error) (*T, error) {
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}

	return &fila, nil
}
