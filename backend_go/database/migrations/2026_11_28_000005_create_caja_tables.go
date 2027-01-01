package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func createCajaTables(ctx context.Context) error {
	if err := schema.Create(ctx, "cajas", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		// true mientras está abierta y null al cerrar: solo una abierta por bodega.
		table.Boolean("abierta").Nullable().Default(true)
		table.Decimal("monto_apertura", 12, 2)
		table.ForeignID("abierta_por").Nullable().References("users").NullOnDelete()
		table.DateTime("abierta_el")
		table.ForeignID("cerrada_por").Nullable().References("users").NullOnDelete()
		table.DateTime("cerrada_el").Nullable()
		table.Decimal("monto_esperado", 12, 2).Nullable()
		table.Decimal("monto_contado", 12, 2).Nullable()
		table.Decimal("diferencia", 12, 2).Nullable()
		table.String("observacion").Length(255).Nullable()
		table.Timestamps()
		table.Unique("empresa_id", "abierta")
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "caja_movimientos", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.ForeignID("caja_id").References("cajas").CascadeOnDelete()
		table.ForeignID("usuario_id").Nullable().References("users").NullOnDelete()
		table.String("tipo").Length(10)
		table.Decimal("monto", 12, 2)
		table.String("motivo").Length(150)
		table.DateTime("fecha")
		table.String("referencia_externa").Length(64).Nullable()
		table.Unique("empresa_id", "referencia_externa")
	}); err != nil {
		return err
	}
	return schema.Alter(ctx, "ventas", func(table *schema.Blueprint) {
		// El turno en el que se cobró; null si la caja estaba cerrada.
		table.ForeignID("caja_id").Nullable().After("usuario_id").References("cajas").NullOnDelete()
	})
}
