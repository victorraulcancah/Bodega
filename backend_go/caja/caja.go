// Package caja son los turnos de caja: abrir, mover efectivo y cuadrar.
package caja

import (
	"context"
	"database/sql"
	"errors"
	"go.laravel.com/date"

	"go.laravel.com/db"
	"go.laravel.com/model"

	"app/falla"
	"app/inquilino"
	"app/inventario"
	"app/models"
)

// Estado es un turno con lo que debería haber en el cajón.
type Estado struct {
	Caja     models.Caja
	Cobros   []models.Cobro
	Ingresos float64
	Egresos  float64
	Esperado float64
}

// Reservar toma el turno de la bodega: la fila de la empresa hace de cerrojo.
func Reservar(ctx context.Context, empresa int64) error {
	_, err := model.Query[models.Empresa]().WhereEq("id", empresa).LockForUpdate().First(ctx)

	return err
}

// Abierta es la caja abierta de la bodega, o nil.
func Abierta(ctx context.Context, empresa int64, bloquear bool) (*models.Caja, error) {
	consulta := inquilino.Consulta[models.Caja](ctx).WhereEq("empresa_id", empresa).WhereEq("abierta", true)
	if bloquear {
		consulta = consulta.LockForUpdate()
	}
	caja, err := consulta.First(ctx)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}

	return &caja, err
}

// TomarTurno reserva la bodega y devuelve su caja abierta, si la hay.
func TomarTurno(ctx context.Context, usuario *models.User) (*models.Caja, error) {
	if err := Reservar(ctx, *usuario.EmpresaID); err != nil {
		return nil, err
	}

	return Abierta(ctx, *usuario.EmpresaID, true)
}

// La caja abierta, siempre que sea la que la app cree que está abierta.
func tomarAbierta(ctx context.Context, usuario *models.User, id int64) (*models.Caja, error) {
	caja, err := TomarTurno(ctx, usuario)
	if err != nil {
		return nil, err
	}
	if caja == nil || caja.ID != id {
		return nil, falla.Campo("caja", "Esa caja ya se cerró. Actualiza para ver cómo está.")
	}

	return caja, nil
}

// Calcular arma el estado de un turno.
func Calcular(ctx context.Context, caja *models.Caja) (*Estado, error) {
	var cobros []models.Cobro
	var err error
	// Un turno cerrado muestra lo que tenía al cerrarse.
	if caja.CobrosCierre != nil {
		cobros = caja.CobrosCierre.V
	} else if cobros, err = cobrosDe(ctx, caja.ID); err != nil {
		return nil, err
	}

	type total struct {
		Tipo  string
		Total float64
	}
	totales, err := db.Table("caja_movimientos").SelectRaw("tipo, SUM(monto) total").
		WhereEq("caja_id", caja.ID).WhereNull("anulado_el").GroupBy("tipo").Get[total](ctx)
	if err != nil {
		return nil, err
	}
	estado := &Estado{Cobros: cobros}
	for _, t := range totales {
		if t.Tipo == models.Ingreso {
			estado.Ingresos = t.Total
		} else {
			estado.Egresos = t.Total
		}
	}

	// Solo el efectivo está en el cajón.
	efectivo := 0.0
	for _, cobro := range cobros {
		if cobro.Tipo == models.Efectivo {
			efectivo += cobro.Total
		}
	}
	estado.Esperado = inventario.Redondear(caja.MontoApertura+efectivo+estado.Ingresos-estado.Egresos, 2)

	detalle, err := model.Query[models.Caja]().With("movimientos.usuario", "abrio", "cerro").Find(ctx, caja.ID)
	if err != nil {
		return nil, err
	}
	estado.Caja = detalle

	return estado, nil
}

func cobrosDe(ctx context.Context, caja int64) ([]models.Cobro, error) {
	cobros, err := db.Table("ventas").
		SelectRaw("medio_pago_nombre nombre, medio_pago_tipo tipo, SUM(total) total, COUNT(*) cantidad").
		WhereEq("caja_id", caja).GroupBy("medio_pago_nombre", "medio_pago_tipo").OrderBy("nombre").
		Get[models.Cobro](ctx)
	if cobros == nil {
		cobros = []models.Cobro{}
	}

	return cobros, err
}

// Actual es el estado de la caja abierta, o nil si está cerrada.
func Actual(ctx context.Context, usuario *models.User) (*Estado, error) {
	caja, err := Abierta(ctx, *usuario.EmpresaID, false)
	if err != nil || caja == nil {
		return nil, err
	}

	return Calcular(ctx, caja)
}

// Abrir empieza un turno.
func Abrir(ctx context.Context, usuario *models.User, apertura float64) (*Estado, error) {
	nueva, err := db.TransactionValueWithAttempts(ctx, 3, func(ctx context.Context) (*models.Caja, error) {
		abierta, err := TomarTurno(ctx, usuario)
		if err != nil {
			return nil, err
		}
		if abierta != nil {
			return nil, falla.Campo("caja", "La caja ya está abierta.")
		}
		si := true
		caja := models.Caja{
			EmpresaID: *usuario.EmpresaID, Abierta: &si, MontoApertura: inventario.Redondear(apertura, 2),
			AbiertaPor: &usuario.ID, AbiertaEl: date.Now(ctx),
		}

		return &caja, model.Create(ctx, &caja)
	})
	if err != nil {
		return nil, err
	}

	return Calcular(ctx, nueva)
}

// Movimiento es un ingreso o egreso que anota el usuario.
type Movimiento struct {
	CajaID     int64
	Tipo       string
	Monto      float64
	Motivo     string
	Referencia string
}

// Mover anota efectivo que entra o sale.
func Mover(ctx context.Context, usuario *models.User, m Movimiento) (*Estado, error) {
	// Si la app reintenta, no se anota dos veces.
	if anterior, err := yaAnotado(ctx, usuario, m.Referencia); err != nil || anterior != nil {
		return anterior, err
	}

	caja, err := db.TransactionValueWithAttempts(ctx, 3, func(ctx context.Context) (*models.Caja, error) {
		caja, err := tomarAbierta(ctx, usuario, m.CajaID)
		if err != nil {
			return nil, err
		}
		monto := inventario.Redondear(m.Monto, 2)
		if m.Tipo == models.Egreso {
			if err := exigirEfectivo(ctx, caja, monto); err != nil {
				return nil, err
			}
		}
		movimiento := models.CajaMovimiento{
			EmpresaID: *usuario.EmpresaID, CajaID: caja.ID, UsuarioID: &usuario.ID,
			Tipo: m.Tipo, Monto: monto, Motivo: m.Motivo, Fecha: date.Now(ctx),
		}
		if m.Referencia != "" {
			movimiento.ReferenciaExterna = &m.Referencia
		}

		return caja, model.Create(ctx, &movimiento)
	})
	if db.IsUniqueViolation(err) {
		if anterior, otro := yaAnotado(ctx, usuario, m.Referencia); otro != nil || anterior != nil {
			return anterior, otro
		}
	}
	if err != nil {
		return nil, err
	}

	return Calcular(ctx, caja)
}

func yaAnotado(ctx context.Context, usuario *models.User, referencia string) (*Estado, error) {
	if referencia == "" {
		return nil, nil
	}
	movimiento, err := inquilino.Consulta[models.CajaMovimiento](ctx).
		WhereEq("empresa_id", *usuario.EmpresaID).WhereEq("referencia_externa", referencia).First(ctx)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	caja, err := inquilino.Buscar[models.Caja](ctx, movimiento.CajaID)
	if err != nil {
		return nil, err
	}

	return Calcular(ctx, caja)
}

// Cerrar cuadra el turno con lo contado.
func Cerrar(ctx context.Context, usuario *models.User, id int64, contado float64, observacion *string) (*Estado, error) {
	caja, err := db.TransactionValueWithAttempts(ctx, 3, func(ctx context.Context) (*models.Caja, error) {
		caja, err := tomarAbierta(ctx, usuario, id)
		if err != nil {
			return nil, err
		}
		estado, err := Calcular(ctx, caja)
		if err != nil {
			return nil, err
		}
		cobros, err := cobrosDe(ctx, caja.ID)
		if err != nil {
			return nil, err
		}
		ahora := date.Now(ctx)
		contado := inventario.Redondear(contado, 2)
		// Positiva sobra, negativa falta.
		diferencia := inventario.Redondear(contado-estado.Esperado, 2)
		caja.Abierta, caja.CerradaPor, caja.CerradaEl = nil, &usuario.ID, &ahora
		caja.MontoEsperado, caja.MontoContado, caja.Diferencia = &estado.Esperado, &contado, &diferencia
		caja.Observacion = observacion
		caja.CobrosCierre = &db.JSON[[]models.Cobro]{V: cobros}

		return caja, model.Save(ctx, caja)
	})
	if err != nil {
		return nil, err
	}

	return Calcular(ctx, caja)
}

// AnularMovimiento quita uno anotado a mano en el turno abierto.
func AnularMovimiento(ctx context.Context, usuario *models.User, id int64) (*Estado, error) {
	movimiento, err := inquilino.Buscar[models.CajaMovimiento](ctx, id)
	if err != nil {
		return nil, err
	}

	caja, err := db.TransactionValueWithAttempts(ctx, 3, func(ctx context.Context) (*models.Caja, error) {
		caja, err := tomarAbierta(ctx, usuario, movimiento.CajaID)
		if err != nil {
			return nil, err
		}
		actual, err := inquilino.Buscar[models.CajaMovimiento](ctx, id)
		if err != nil {
			return nil, err
		}
		if actual.Automatico {
			return nil, falla.Campo("movimiento", "Lo anotó el sistema: anula la venta o el pago que lo generó.")
		}
		if actual.AnuladoEl != nil {
			return caja, nil
		}

		return caja, quitar(ctx, usuario, caja, actual)
	})
	if err != nil {
		return nil, err
	}

	return Calcular(ctx, caja)
}

// RegistrarAutomatico anota lo que genera el sistema (una devolución, un cobro).
func RegistrarAutomatico(ctx context.Context, usuario *models.User, caja *models.Caja, tipo string, monto float64, motivo string) (*models.CajaMovimiento, error) {
	if tipo == models.Egreso {
		if err := exigirEfectivo(ctx, caja, monto); err != nil {
			return nil, err
		}
	}
	movimiento := models.CajaMovimiento{
		EmpresaID: *usuario.EmpresaID, CajaID: caja.ID, UsuarioID: &usuario.ID,
		Tipo: tipo, Monto: monto, Motivo: motivo, Fecha: date.Now(ctx), Automatico: true,
	}

	return &movimiento, model.Create(ctx, &movimiento)
}

// DevolverVenta saca de la caja lo de una venta anulada. Devuelve true si la
// venta debe dejar de contar en el turno abierto.
func DevolverVenta(ctx context.Context, usuario *models.User, venta *models.Venta) (bool, error) {
	caja, err := TomarTurno(ctx, usuario)
	if err != nil {
		return false, err
	}
	efectivo := venta.MedioPagoTipo == models.Efectivo

	// Del turno abierto: simplemente deja de contar.
	if caja != nil && esDe(venta, caja) {
		if efectivo {
			if err := exigirEfectivo(ctx, caja, venta.Total); err != nil {
				return false, err
			}
		}

		return true, nil
	}
	if !efectivo {
		return false, nil
	}

	// Un turno cerrado no se toca: el dinero sale de la caja de ahora.
	if caja != nil {
		_, err := RegistrarAutomatico(ctx, usuario, caja, models.Egreso, venta.Total, "Devolución "+venta.NumeroCompleto())

		return false, err
	}
	if venta.CajaID != nil {
		return false, falla.Campo("caja", "Abre la caja para registrar la devolución del efectivo.")
	}

	return false, nil
}

// EsDelTurno dice si la venta es de la caja abierta ahora.
func EsDelTurno(ctx context.Context, usuario *models.User, venta *models.Venta) (bool, error) {
	caja, err := Abierta(ctx, *usuario.EmpresaID, false)

	return caja != nil && esDe(venta, caja), err
}

// CorregirVenta ajusta el efectivo cuando una venta cambia.
func CorregirVenta(ctx context.Context, usuario *models.User, venta *models.Venta, efectivo float64, mover bool) error {
	caja, err := TomarTurno(ctx, usuario)
	if err != nil {
		return err
	}
	antes := 0.0
	if venta.MedioPagoTipo == models.Efectivo {
		antes = venta.Total
	}
	diferencia := inventario.Redondear(efectivo-antes, 2)

	// La del turno abierto se cuenta desde la venta: basta con cambiarla.
	if caja != nil && esDe(venta, caja) {
		if diferencia < 0 {
			return exigirEfectivo(ctx, caja, -diferencia)
		}

		return nil
	}
	if err := conservarCierre(ctx, venta.CajaID); err != nil {
		return err
	}
	if !mover || (diferencia > -0.001 && diferencia < 0.001) {
		return nil
	}
	if caja == nil {
		return falla.Campo("caja", "Abre la caja para registrar la diferencia, o indica que el dinero no se movió.")
	}

	tipo := models.Ingreso
	if diferencia < 0 {
		tipo, diferencia = models.Egreso, -diferencia
	}
	_, err = RegistrarAutomatico(ctx, usuario, caja, tipo, diferencia, "Corrección "+venta.NumeroCompleto())

	return err
}

// Los turnos cerrados antes de que se guardara su resumen lo guardan ahora.
func conservarCierre(ctx context.Context, id *int64) error {
	if id == nil {
		return nil
	}
	caja, err := inquilino.Consulta[models.Caja](ctx).LockForUpdate().Find(ctx, *id)
	if errors.Is(err, sql.ErrNoRows) {
		return nil
	}
	if err != nil || caja.CobrosCierre != nil {
		return err
	}
	cobros, err := cobrosDe(ctx, caja.ID)
	if err != nil {
		return err
	}
	caja.CobrosCierre = &db.JSON[[]models.Cobro]{V: cobros}

	return model.Save(ctx, &caja)
}

func quitar(ctx context.Context, usuario *models.User, caja *models.Caja, movimiento *models.CajaMovimiento) error {
	if movimiento.Tipo == models.Ingreso {
		if err := exigirEfectivo(ctx, caja, movimiento.Monto); err != nil {
			return err
		}
	}
	ahora := date.Now(ctx)
	movimiento.AnuladoEl, movimiento.AnuladoPor = &ahora, &usuario.ID

	return model.Save(ctx, movimiento)
}

// Que en el cajón haya al menos ese efectivo.
func exigirEfectivo(ctx context.Context, caja *models.Caja, monto float64) error {
	estado, err := Calcular(ctx, caja)
	if err != nil {
		return err
	}
	if monto > estado.Esperado+0.001 {
		return falla.Campo("monto", "No hay tanto efectivo: en caja hay S/ "+inventario.Soles(estado.Esperado)+".")
	}

	return nil
}

func esDe(venta *models.Venta, caja *models.Caja) bool {
	return venta.CajaID != nil && *venta.CajaID == caja.ID
}

// Revertir devuelve el efectivo que un movimiento puso o sacó.
func Revertir(ctx context.Context, usuario *models.User, movimiento *models.CajaMovimiento, monto float64, motivo string) error {
	caja, err := TomarTurno(ctx, usuario)
	if err != nil {
		return err
	}
	if caja == nil {
		return falla.Campo("caja", "Abre la caja para mover ese efectivo.")
	}
	// Si es entero y de este turno basta con anularlo.
	if diferencia := movimiento.Monto - monto; movimiento.CajaID == caja.ID && movimiento.AnuladoEl == nil &&
		diferencia > -0.001 && diferencia < 0.001 {
		return quitar(ctx, usuario, caja, movimiento)
	}
	contrario := models.Ingreso
	if movimiento.Tipo == models.Ingreso {
		contrario = models.Egreso
	}
	_, err = RegistrarAutomatico(ctx, usuario, caja, contrario, monto, motivo)

	return err
}
