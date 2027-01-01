// Package cuentas es lo que los clientes deben y lo que la bodega debe.
package cuentas

import (
	"cmp"
	"context"
	"database/sql"
	"errors"
	"math"
	"slices"
	"strings"

	"go.laravel.com/date"
	"go.laravel.com/db"
	"go.laravel.com/model"

	"app/acceso"
	"app/caja"
	"app/contactos"
	"app/credito"
	"app/falla"
	"app/inquilino"
	"app/inventario"
	"app/mediospago"
	"app/models"
	"app/respuesta"
)

type Persona struct {
	ID        *int64  `json:"id"`
	Nombre    string  `json:"nombre"`
	Documento *string `json:"documento"`
	Telefono  *string `json:"telefono"`
}

func persona(c models.Contacto) Persona {
	return Persona{&c.ID, c.Nombre, c.Documento, c.Telefono}
}

type Pago struct {
	ID          int64   `json:"id"`
	Monto       float64 `json:"monto"`
	Medio       string  `json:"medio"`
	MedioPagoID *int64  `json:"medio_pago_id"`
	Fecha       string  `json:"fecha"`
	// Para corregirlo: si ese dinero pasó por la caja y si fue en el turno
	// abierto.
	DeAnticipo bool `json:"de_anticipo"`
	EnEfectivo bool `json:"en_efectivo"`
	DelTurno   bool `json:"del_turno"`
}

// Documento es una venta fiada o una deuda.
type Documento struct {
	ID         int64   `json:"id"`
	ContactoID *int64  `json:"contacto_id"`
	Concepto   string  `json:"concepto"`
	Fecha      string  `json:"fecha"`
	Vence      *string `json:"vence"`
	// Las que vienen de una compra se anulan con ella.
	Manual bool    `json:"manual"`
	Total  float64 `json:"total"`
	Pagado float64 `json:"pagado"`
	Saldo  float64 `json:"saldo"`
	Abonos []Pago  `json:"abonos"`
}

type Cuenta struct {
	Contacto   Persona     `json:"contacto"`
	Saldo      float64     `json:"saldo"`
	Documentos []Documento `json:"documentos"`
}

type AFavor struct {
	Contacto Persona `json:"contacto"`
	Saldo    float64 `json:"saldo"`
}

type Resumen struct {
	Total   float64  `json:"total"`
	Cuentas []Cuenta `json:"cuentas"`
	// Clientes que dejaron plata por adelantado; solo al cobrar.
	AFavor []AFavor `json:"a_favor,omitzero"`
}

// Si el abono se anotó en el turno que está abierto.
func esDelTurno(turno *models.Caja, abono models.Abono) bool {
	if turno == nil {
		return false
	}
	if abono.MovimientoCaja != nil {
		return abono.MovimientoCaja.CajaID == turno.ID
	}

	return !abono.Fecha.Before(turno.AbiertaEl)
}

func pagos(turno *models.Caja, cobro bool, abonos []models.Abono) []Pago {
	lista := []Pago{}
	for _, a := range abonos {
		enEfectivo := a.CajaMovimientoID != nil
		if cobro {
			enEfectivo = a.MedioPagoTipo == models.Efectivo
		}
		lista = append(lista, Pago{
			ID: a.ID, Monto: a.Monto, Medio: a.MedioPagoNombre, MedioPagoID: a.MedioPagoID,
			Fecha: a.Fecha.Format(respuesta.FechaHora), DeAnticipo: a.DeAnticipo,
			EnEfectivo: enEfectivo, DelTurno: esDelTurno(turno, a),
		})
	}

	return lista
}

func turnoDe(ctx context.Context, empresa int64) (*models.Caja, error) {
	return caja.Abierta(ctx, empresa, false)
}

func deVentas(ctx context.Context, ventas []models.Venta) ([]Documento, error) {
	var lista []Documento
	if len(ventas) == 0 {
		return lista, nil
	}
	turno, err := turnoDe(ctx, ventas[0].EmpresaID)
	if err != nil {
		return nil, err
	}
	for _, v := range ventas {
		pagado := inventario.Redondear(v.Pagado(), 2)
		lista = append(lista, Documento{
			ID: v.ID, ContactoID: v.ClienteID, Concepto: v.NumeroCompleto(), Fecha: v.Fecha.Format(respuesta.FechaHora),
			Total: v.Total, Pagado: pagado, Saldo: inventario.Redondear(v.Total-pagado, 2),
			Abonos: pagos(turno, true, v.Abonos),
		})
	}

	return lista, nil
}

func deDeudas(ctx context.Context, deudas []models.Deuda) ([]Documento, error) {
	var lista []Documento
	if len(deudas) == 0 {
		return lista, nil
	}
	turno, err := turnoDe(ctx, deudas[0].EmpresaID)
	if err != nil {
		return nil, err
	}
	for _, d := range deudas {
		pagado := inventario.Redondear(d.Pagado(), 2)
		var vence *string
		if d.Vence != nil {
			texto := d.Vence.String()
			vence = &texto
		}
		lista = append(lista, Documento{
			ID: d.ID, ContactoID: &d.ProveedorID, Concepto: d.Concepto, Fecha: d.Fecha.Format(respuesta.FechaHora),
			Vence: vence, Manual: d.CompraID == nil,
			Total: d.Monto, Pagado: pagado, Saldo: inventario.Redondear(d.Monto-pagado, 2),
			Abonos: pagos(turno, false, d.Abonos),
		})
	}

	return lista, nil
}

const (
	abonadoVenta = "(select coalesce(sum(a.monto), 0) from abonos a where a.venta_id = ventas.id and a.anulado_el is null)"
	abonadoDeuda = "(select coalesce(sum(a.monto), 0) from abonos a where a.deuda_id = deudas.id and a.anulado_el is null)"
)

// Lo que aún se debe, de lo más viejo. Sin contacto, de todos.
func documentos(ctx context.Context, tipo string, contacto int64, bloquear bool) ([]Documento, error) {
	if tipo == models.AbonoCobro {
		consulta := inquilino.Consulta[models.Venta](ctx).
			WhereEq("medio_pago_tipo", models.Credito).WhereNull("anulada_el").
			WhereRaw("total > " + abonadoVenta + " + 0.001")
		if contacto != 0 {
			consulta = consulta.WhereEq("cliente_id", contacto)
		}
		if bloquear {
			consulta = consulta.LockForUpdate()
		}
		ventas, err := consulta.With("abonos.movimiento_caja").OrderBy("id").Get(ctx)
		if err != nil {
			return nil, err
		}

		return deVentas(ctx, ventas)
	}

	consulta := inquilino.Consulta[models.Deuda](ctx).WhereNull("anulada_el").WhereRaw("monto > " + abonadoDeuda + " + 0.001")
	if contacto != 0 {
		consulta = consulta.WhereEq("proveedor_id", contacto)
	}
	if bloquear {
		consulta = consulta.LockForUpdate()
	}
	deudas, err := consulta.With("abonos.movimiento_caja").OrderBy("id").Get(ctx)
	if err != nil {
		return nil, err
	}

	return deDeudas(ctx, deudas)
}

func sumarSaldos(lista []Documento) float64 {
	total := 0.0
	for _, d := range lista {
		total += d.Saldo
	}

	return inventario.Redondear(total, 2)
}

func porPersona(ctx context.Context, lista []Documento) ([]Cuenta, error) {
	var ids []int64
	for _, d := range lista {
		if d.ContactoID != nil {
			ids = append(ids, *d.ContactoID)
		}
	}
	personas := map[int64]models.Contacto{}
	if len(ids) > 0 {
		contactos, err := inquilino.Consulta[models.Contacto](ctx).WhereIn("id", ids).Get(ctx)
		if err != nil {
			return nil, err
		}
		for _, c := range contactos {
			personas[c.ID] = c
		}
	}

	cuentas := []Cuenta{}
	posicion := map[int64]int{}
	for _, d := range lista {
		id := int64(0)
		if d.ContactoID != nil {
			id = *d.ContactoID
		}
		i, ya := posicion[id]
		if !ya {
			i = len(cuentas)
			posicion[id] = i
			cuenta := Cuenta{Contacto: Persona{Nombre: "Sin nombre"}}
			if c, ok := personas[id]; ok {
				cuenta.Contacto = persona(c)
			}
			cuentas = append(cuentas, cuenta)
		}
		cuentas[i].Documentos = append(cuentas[i].Documentos, d)
	}
	for i := range cuentas {
		cuentas[i].Saldo = sumarSaldos(cuentas[i].Documentos)
	}

	return cuentas, nil
}

// Clientes con plata dejada por adelantado, por nombre.
func aFavor(ctx context.Context) ([]AFavor, error) {
	ids, err := inquilino.Consulta[models.Anticipo](ctx).Pluck[int64](ctx, "cliente_id")
	if err != nil {
		return nil, err
	}
	lista := []AFavor{}
	if len(ids) == 0 {
		return lista, nil
	}
	slices.Sort(ids)
	clientes, err := inquilino.Consulta[models.Contacto](ctx).WhereIn("id", slices.Compact(ids)).OrderBy("nombre").Get(ctx)
	if err != nil {
		return nil, err
	}
	for _, cliente := range clientes {
		saldo, err := credito.AFavor(ctx, cliente.ID, false)
		if err != nil {
			return nil, err
		}
		if saldo > 0.001 {
			lista = append(lista, AFavor{persona(cliente), saldo})
		}
	}

	return lista, nil
}

// Pendientes es lo que falta cobrar o pagar, primero quien más debe.
func Pendientes(ctx context.Context, tipo string) (*Resumen, error) {
	lista, err := documentos(ctx, tipo, 0, false)
	if err != nil {
		return nil, err
	}
	cuentas, err := porPersona(ctx, lista)
	if err != nil {
		return nil, err
	}
	slices.SortStableFunc(cuentas, func(a, b Cuenta) int { return cmp.Compare(b.Saldo, a.Saldo) })

	resumen := &Resumen{Total: sumarSaldos(lista), Cuentas: cuentas}
	if tipo == models.AbonoCobro {
		resumen.AFavor, err = aFavor(ctx)
	}

	return resumen, err
}

// Total es lo que falta cobrar o pagar en la bodega, sumado por la base de datos.
func Total(ctx context.Context, empresa int64, tipo string) (float64, error) {
	consulta := db.Table("ventas").WhereEq("empresa_id", empresa).
		WhereEq("medio_pago_tipo", models.Credito).WhereNull("anulada_el").
		WhereRaw("total > " + abonadoVenta + " + 0.001").
		SelectRaw("COALESCE(SUM(total - " + abonadoVenta + "), 0) total")
	if tipo == models.AbonoPago {
		consulta = db.Table("deudas").WhereEq("empresa_id", empresa).WhereNull("anulada_el").
			WhereRaw("monto > " + abonadoDeuda + " + 0.001").
			SelectRaw("COALESCE(SUM(monto - " + abonadoDeuda + "), 0) total")
	}
	filas, err := consulta.Get[struct{ Total float64 }](ctx)
	if err != nil || len(filas) == 0 {
		return 0, err
	}

	return inventario.Redondear(filas[0].Total, 2), nil
}

// Saldadas es lo último que se terminó de pagar.
func Saldadas(ctx context.Context, tipo string) (*Resumen, error) {
	var lista []Documento
	const limite = 100

	if tipo == models.AbonoCobro {
		ventas, err := inquilino.Consulta[models.Venta](ctx).
			WhereEq("medio_pago_tipo", models.Credito).WhereNull("anulada_el").
			WhereRaw("exists (select 1 from abonos a where a.venta_id = ventas.id and a.anulado_el is null)").
			WhereRaw("total <= " + abonadoVenta + " + 0.001").
			With("abonos.movimiento_caja").
			OrderByRaw("(select max(a.id) from abonos a where a.venta_id = ventas.id and a.anulado_el is null) desc").
			Limit(limite).Get(ctx)
		if err != nil {
			return nil, err
		}
		if lista, err = deVentas(ctx, ventas); err != nil {
			return nil, err
		}
	} else {
		deudas, err := inquilino.Consulta[models.Deuda](ctx).WhereNull("anulada_el").
			WhereRaw("exists (select 1 from abonos a where a.deuda_id = deudas.id and a.anulado_el is null)").
			WhereRaw("monto <= " + abonadoDeuda + " + 0.001").
			With("abonos.movimiento_caja").
			OrderByRaw("(select max(a.id) from abonos a where a.deuda_id = deudas.id and a.anulado_el is null) desc").
			Limit(limite).Get(ctx)
		if err != nil {
			return nil, err
		}
		if lista, err = deDeudas(ctx, deudas); err != nil {
			return nil, err
		}
	}

	total := 0.0
	for _, d := range lista {
		total += d.Pagado
	}
	cuentas, err := porPersona(ctx, lista)

	return &Resumen{Total: inventario.Redondear(total, 2), Cuentas: cuentas}, err
}

// Abonar es un cobro o un pago a cuenta de lo que se debe.
type Abonar struct {
	ContactoID  int64
	Monto       float64
	MedioPagoID int64
	// Solo al pagar en efectivo: si el dinero sale del cajón.
	DeCaja     bool
	Referencia string
}

func yaAbonado(ctx context.Context, empresa int64, referencia string) (bool, error) {
	if referencia == "" {
		return false, nil
	}

	return inquilino.Consulta[models.Abono](ctx).WhereEq("empresa_id", empresa).
		WhereEq("referencia_externa", referencia).Exists(ctx)
}

// El medio con el que se paga una cuenta no puede ser fiado.
func medioPara(ctx context.Context, usuario *models.User, id int64) (*models.MedioPago, error) {
	medio, err := mediospago.ParaCobrar(ctx, usuario, id)
	if err == nil && medio.Tipo == models.Credito {
		return nil, falla.Campo("medio_pago_id", "Elige con qué se paga: no puede ser fiado.")
	}

	return medio, err
}

func opcional(texto string) *string {
	if texto == "" {
		return nil
	}

	return &texto
}

// Registrar reparte el monto entre lo que se debe, empezando por lo más viejo.
func Registrar(ctx context.Context, usuario *models.User, tipo string, a Abonar) error {
	cobro := tipo == models.AbonoCobro
	quien := models.Proveedor
	if cobro {
		quien = models.Cliente
	}
	contacto, err := contactos.Exigir(ctx, quien, a.ContactoID, "contacto_id")
	if err != nil {
		return err
	}
	medio, err := medioPara(ctx, usuario, a.MedioPagoID)
	if err != nil {
		return err
	}

	return db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		// El turno de la bodega: dos abonos a la vez no pagan lo mismo.
		turno, err := caja.TomarTurno(ctx, usuario)
		if err != nil {
			return err
		}
		if repetido, err := yaAbonado(ctx, *usuario.EmpresaID, a.Referencia); err != nil || repetido {
			return err
		}

		lista, err := documentos(ctx, tipo, contacto.ID, true)
		if err != nil {
			return err
		}
		saldo := sumarSaldos(lista)
		monto := inventario.Redondear(a.Monto, 2)
		if monto > saldo+0.001 {
			que := "pagar."
			if cobro {
				que = "cobrar."
			}

			return falla.Campo("monto", "Solo hay S/ "+inventario.Soles(saldo)+" por "+que)
		}

		var movimiento *int64
		// Lo cobrado en efectivo entra al cajón; un pago sale de él si se dice.
		tocaCaja := medio.Tipo == models.Efectivo && (cobro || a.DeCaja)
		if tocaCaja && !cobro && turno == nil {
			return falla.Campo("de_caja", "La caja está cerrada: ábrela o indica que el dinero no salió de ella.")
		}
		if tocaCaja && turno != nil {
			tipoCaja, motivo := models.Egreso, "Pago a "+contacto.Nombre
			if cobro {
				tipoCaja, motivo = models.Ingreso, "Cobro a "+contacto.Nombre
			}
			m, err := caja.RegistrarAutomatico(ctx, usuario, turno, tipoCaja, monto, inventario.Recortar(motivo, 150))
			if err != nil {
				return err
			}
			movimiento = &m.ID
		}

		for _, documento := range lista {
			if monto < 0.001 {
				break
			}
			parte := inventario.Redondear(min(monto, documento.Saldo), 2)
			monto = inventario.Redondear(monto-parte, 2)

			abono := models.Abono{
				EmpresaID: *usuario.EmpresaID, Tipo: tipo, Monto: parte,
				MedioPagoID: &medio.ID, MedioPagoNombre: medio.Nombre, MedioPagoTipo: medio.Tipo,
				CajaMovimientoID: movimiento, UsuarioID: &usuario.ID, Fecha: date.Now(ctx),
				ReferenciaExterna: opcional(a.Referencia),
			}
			if cobro {
				abono.VentaID = &documento.ID
			} else {
				abono.DeudaID = &documento.ID
			}
			if err := model.Create(ctx, &abono); err != nil {
				return err
			}
		}

		return nil
	})
}

// El permiso depende de si es un cobro o un pago.
func exigirPermiso(ctx context.Context, usuario *models.User, tipo string) error {
	permiso := "cuentas-por-pagar.pagar"
	if tipo == models.AbonoCobro {
		permiso = "cuentas-por-cobrar.cobrar"
	}
	puede, err := acceso.Puede(ctx, usuario, permiso)
	if err == nil && !puede {
		return falla.SinPermiso()
	}

	return err
}

func bloquearAbono(ctx context.Context, id int64) (*models.Abono, error) {
	abono, err := inquilino.Consulta[models.Abono](ctx).LockForUpdate().With("movimiento_caja").Find(ctx, id)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, falla.NoEncontrado()
	}

	return &abono, err
}

func anular(ctx context.Context, usuario *models.User, abono *models.Abono) error {
	ahora := date.Now(ctx)
	abono.AnuladoEl, abono.AnuladoPor = &ahora, &usuario.ID

	return model.Save(ctx, abono)
}

// Correccion cambia el monto o el medio de un abono.
type Correccion struct {
	Monto       float64
	MedioPagoID int64
	// En un pago en efectivo: si el dinero salió del cajón.
	DeCaja *bool
	// Si es de otro turno: si la diferencia se mueve ahora.
	MoverCaja  *bool
	Referencia string
}

// Editar anula el abono y anota otro con lo corregido.
func Editar(ctx context.Context, usuario *models.User, abono *models.Abono, c Correccion) error {
	if err := exigirPermiso(ctx, usuario, abono.Tipo); err != nil {
		return err
	}
	medio, err := medioPara(ctx, usuario, c.MedioPagoID)
	if err != nil {
		return err
	}

	return db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		turno, err := caja.TomarTurno(ctx, usuario)
		if err != nil {
			return err
		}
		if repetido, err := yaAbonado(ctx, *usuario.EmpresaID, c.Referencia); err != nil || repetido {
			return err
		}

		anterior, err := bloquearAbono(ctx, abono.ID)
		if err != nil {
			return err
		}
		cobro := anterior.Tipo == models.AbonoCobro
		if anterior.AnuladoEl != nil {
			que := "pago"
			if cobro {
				que = "cobro"
			}

			return falla.Campo("abono", "Ese "+que+" ya se anuló o se cambió.")
		}
		if anterior.DeAnticipo {
			return falla.Campo("abono", "Ese cobro salió de un anticipo: anúlalo y el dinero vuelve a su favor.")
		}

		total, err := totalDelDocumento(ctx, anterior)
		if err != nil {
			return err
		}
		columna, documento := "deuda_id", anterior.DeudaID
		if cobro {
			columna, documento = "venta_id", anterior.VentaID
		}
		otros, err := inquilino.Consulta[models.Abono](ctx).WhereEq(columna, *documento).WhereNull("anulado_el").
			WhereNe("id", anterior.ID).Get(ctx)
		if err != nil {
			return err
		}
		cabe := total
		for _, otro := range otros {
			cabe -= otro.Monto
		}
		cabe = inventario.Redondear(cabe, 2)
		monto := inventario.Redondear(c.Monto, 2)
		if monto > cabe+0.001 {
			return falla.Campo("monto", "Como mucho S/ "+inventario.Soles(cabe)+" en este documento.")
		}

		movimiento, err := corregirCaja(ctx, usuario, turno, anterior, medio.Tipo, monto, c)
		if err != nil {
			return err
		}
		if err := anular(ctx, usuario, anterior); err != nil {
			return err
		}
		// La fecha es la del pago: esto solo lo corrige.
		nuevo := models.Abono{
			EmpresaID: anterior.EmpresaID, Tipo: anterior.Tipo, VentaID: anterior.VentaID, DeudaID: anterior.DeudaID,
			Fecha: anterior.Fecha, Monto: monto,
			MedioPagoID: &medio.ID, MedioPagoNombre: medio.Nombre, MedioPagoTipo: medio.Tipo,
			CajaMovimientoID: movimiento, UsuarioID: &usuario.ID, ReferenciaExterna: opcional(c.Referencia),
		}

		return model.Create(ctx, &nuevo)
	})
}

// Lo que vale la venta o la deuda del abono, bloqueada.
func totalDelDocumento(ctx context.Context, abono *models.Abono) (float64, error) {
	if abono.Tipo == models.AbonoCobro {
		venta, err := inquilino.Consulta[models.Venta](ctx).LockForUpdate().Find(ctx, *abono.VentaID)

		return venta.Total, err
	}
	deuda, err := inquilino.Consulta[models.Deuda](ctx).LockForUpdate().Find(ctx, *abono.DeudaID)

	return deuda.Monto, err
}

// Pone en la caja la diferencia de un abono que se corrige y devuelve el
// movimiento que queda ligado a él.
func corregirCaja(ctx context.Context, usuario *models.User, turno *models.Caja, abono *models.Abono, medio string, monto float64, c Correccion) (*int64, error) {
	cobro := abono.Tipo == models.AbonoCobro
	anterior := abono.MovimientoCaja
	// Un pago solo toca la caja si el dinero sale de ella.
	tocaba := anterior != nil
	if cobro {
		tocaba = abono.MedioPagoTipo == models.Efectivo
	}
	antes, ahora := 0.0, 0.0
	if tocaba {
		antes = abono.Monto
	}
	deCaja := anterior != nil
	if c.DeCaja != nil {
		deCaja = *c.DeCaja
	}
	if medio == models.Efectivo && (cobro || deCaja) {
		ahora = monto
	}
	mover := esDelTurno(turno, *abono) || c.MoverCaja == nil || *c.MoverCaja

	var ligado *int64
	if anterior != nil {
		ligado = &anterior.ID
	}
	if math.Abs(ahora-antes) < 0.001 || !mover {
		if ahora > 0 {
			return ligado, nil
		}

		return nil, nil
	}
	if turno == nil {
		return nil, falla.Campo("caja", "Abre la caja para registrar la diferencia, o indica que el dinero no se movió.")
	}

	tipo, que := models.Egreso, "pago"
	if cobro {
		tipo, que = models.Ingreso, "cobro"
	}
	motivo := "Corrección de un " + que
	var nuevo *int64

	poner := func() error {
		if ahora <= 0 {
			return nil
		}
		m, err := caja.RegistrarAutomatico(ctx, usuario, turno, tipo, ahora, motivo)
		if err == nil {
			nuevo = &m.ID
		}

		return err
	}
	quitar := func() error {
		if antes <= 0 {
			return nil
		}
		if anterior != nil && anterior.CajaID == turno.ID {
			return caja.Revertir(ctx, usuario, anterior, antes, motivo)
		}
		contrario := models.Ingreso
		if tipo == models.Ingreso {
			contrario = models.Egreso
		}
		_, err := caja.RegistrarAutomatico(ctx, usuario, turno, contrario, antes, motivo)

		return err
	}

	// Primero lo que entra: así la caja no se queda corta a medio camino.
	pasos := []func() error{quitar, poner}
	if cobro {
		pasos = []func() error{poner, quitar}
	}
	for _, paso := range pasos {
		if err := paso(); err != nil {
			return nil, err
		}
	}

	return nuevo, nil
}

// Anular deshace un abono y devuelve su efectivo.
func Anular(ctx context.Context, usuario *models.User, abono *models.Abono) error {
	if err := exigirPermiso(ctx, usuario, abono.Tipo); err != nil {
		return err
	}

	return db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		if _, err := caja.TomarTurno(ctx, usuario); err != nil {
			return err
		}
		vigente, err := bloquearAbono(ctx, abono.ID)
		if err != nil || vigente.AnuladoEl != nil {
			return err
		}
		if vigente.MovimientoCaja != nil {
			motivo := "Pago anulado"
			if vigente.Tipo == models.AbonoCobro {
				motivo = "Cobro anulado"
			}
			if err := caja.Revertir(ctx, usuario, vigente.MovimientoCaja, vigente.Monto, motivo); err != nil {
				return err
			}
		}

		return anular(ctx, usuario, vigente)
	})
}

// NuevaDeuda anota algo que se le debe a un proveedor sin que haya una compra.
func NuevaDeuda(ctx context.Context, usuario *models.User, proveedor int64, concepto string, monto float64, vence *date.Date) error {
	contacto, err := contactos.Exigir(ctx, models.Proveedor, proveedor, "proveedor_id")
	if err != nil {
		return err
	}
	deuda := models.Deuda{
		EmpresaID: *usuario.EmpresaID, ProveedorID: contacto.ID, UsuarioID: &usuario.ID,
		Concepto: strings.TrimSpace(concepto), Monto: inventario.Redondear(monto, 2), Fecha: date.Now(ctx), Vence: vence,
	}

	return model.Create(ctx, &deuda)
}

// AnularDeuda quita una deuda anotada a mano y sin pagos.
func AnularDeuda(ctx context.Context, deuda *models.Deuda) error {
	if deuda.CompraID != nil {
		return falla.Campo("deuda", "Esta deuda viene de una compra: anula la compra.")
	}
	pagada, err := inquilino.Consulta[models.Abono](ctx).WhereEq("deuda_id", deuda.ID).WhereNull("anulado_el").Exists(ctx)
	if err != nil {
		return err
	}
	if pagada {
		return falla.Campo("deuda", "Tiene pagos registrados: anúlalos primero.")
	}
	ahora := date.Now(ctx)
	deuda.AnuladaEl = &ahora

	return model.Save(ctx, deuda)
}
