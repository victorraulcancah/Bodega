// Package credito es lo fiado: a quién, cuánto debe y cuánto dejó a cuenta.
package credito

import (
	"context"
	"go.laravel.com/date"

	"app/contactos"
	"app/falla"
	"app/inquilino"
	"app/inventario"
	"app/models"

	"go.laravel.com/model"
)

// Fiados son las ventas al crédito que aún deben algo, de la más vieja.
func Fiados(ctx context.Context, cliente int64, bloquear bool) ([]models.Venta, error) {
	consulta := inquilino.Consulta[models.Venta](ctx).
		WhereEq("medio_pago_tipo", models.Credito).
		WhereNull("anulada_el").
		WhereRaw("total > (select coalesce(sum(a.monto), 0) from abonos a where a.venta_id = ventas.id and a.anulado_el is null) + 0.001").
		WhereEq("cliente_id", cliente)
	if bloquear {
		consulta = consulta.LockForUpdate()
	}

	return consulta.With("abonos").OrderBy("id").Get(ctx)
}

// AFavor es lo que el cliente dejó y aún no gastó.
func AFavor(ctx context.Context, cliente int64, bloquear bool) (float64, error) {
	anticipos := inquilino.Consulta[models.Anticipo](ctx).WhereEq("cliente_id", cliente)
	if bloquear {
		anticipos = anticipos.LockForUpdate()
	}
	entregados, err := anticipos.Get(ctx)
	if err != nil {
		return 0, err
	}
	saldo := 0.0
	for _, anticipo := range entregados {
		saldo += anticipo.Monto
	}

	ventas, err := inquilino.Consulta[models.Venta](ctx).WhereEq("cliente_id", cliente).Pluck[int64](ctx, "id")
	if err != nil || len(ventas) == 0 {
		return inventario.Redondear(saldo, 2), err
	}
	usados := inquilino.Consulta[models.Abono](ctx).WhereEq("de_anticipo", true).
		WhereNull("anulado_el").WhereIn("venta_id", ventas)
	if bloquear {
		usados = usados.LockForUpdate()
	}
	gastados, err := usados.Get(ctx)
	for _, abono := range gastados {
		saldo -= abono.Monto
	}

	return inventario.Redondear(saldo, 2), err
}

// Aplicar paga con lo que el cliente tiene a favor, empezando por lo más viejo.
func Aplicar(ctx context.Context, usuario *models.User, cliente int64) error {
	resta, err := AFavor(ctx, cliente, true)
	if err != nil || resta < 0.001 {
		return err
	}
	fiados, err := Fiados(ctx, cliente, true)
	if err != nil {
		return err
	}
	for _, venta := range fiados {
		parte := inventario.Redondear(min(resta, venta.Total-venta.Pagado()), 2)
		if parte <= 0 {
			continue
		}
		abono := models.Abono{
			EmpresaID: *usuario.EmpresaID, Tipo: models.AbonoCobro, VentaID: &venta.ID, Monto: parte,
			MedioPagoNombre: "Anticipo",
			// No entra a la caja: ese dinero entró cuando lo dejó.
			MedioPagoTipo: models.Digital, DeAnticipo: true, UsuarioID: &usuario.ID, Fecha: date.Now(ctx),
		}
		if err := model.Create(ctx, &abono); err != nil {
			return err
		}
		if resta = inventario.Redondear(resta-parte, 2); resta < 0.001 {
			break
		}
	}

	return nil
}

// Liberar devuelve al cliente lo que esta venta tomó de su anticipo.
func Liberar(ctx context.Context, usuario *models.User, venta *models.Venta) error {
	usados, err := inquilino.Consulta[models.Abono](ctx).
		WhereEq("venta_id", venta.ID).WhereNull("anulado_el").WhereEq("de_anticipo", true).Get(ctx)
	if err != nil {
		return err
	}
	ahora := date.Now(ctx)
	for _, abono := range usados {
		abono.AnuladoEl, abono.AnuladoPor = &ahora, &usuario.ID
		if err := model.Save(ctx, &abono); err != nil {
			return err
		}
	}

	return nil
}

// ExigirLinea falla si el cliente pasaría su línea de crédito.
func ExigirLinea(ctx context.Context, id int64) error {
	cliente, err := contactos.Exigir(ctx, models.Cliente, id, "cliente_id")
	if err != nil || cliente.LimiteCredito == nil {
		return err
	}
	fiados, err := Fiados(ctx, id, true)
	if err != nil {
		return err
	}
	deuda := 0.0
	for _, venta := range fiados {
		deuda += venta.Total - venta.Pagado()
	}
	aFavor, err := AFavor(ctx, id, true)
	if err != nil {
		return err
	}

	neto := inventario.Redondear(inventario.Redondear(deuda, 2)-aFavor, 2)
	if neto > *cliente.LimiteCredito+0.001 {
		return falla.Campo("cliente", cliente.Nombre+" pasaría su línea de crédito de S/ "+
			inventario.Soles(*cliente.LimiteCredito)+": quedaría debiendo S/ "+inventario.Soles(neto)+".")
	}

	return nil
}
