package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func createMediosPagoTable(ctx context.Context) error {
	if err := schema.Create(ctx, "medios_pago", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.String("nombre").Length(60)
		// efectivo, digital o credito: define cómo se cobra.
		table.String("tipo").Length(10)
		table.String("detalle").Length(150).Nullable()
		table.Boolean("activo").Default(true)
		table.Timestamps()
		table.Unique("empresa_id", "nombre")
	}); err != nil {
		return err
	}
	if err := schema.Alter(ctx, "ventas", func(table *schema.Blueprint) {
		table.ForeignID("medio_pago_id").Nullable().After("fecha").References("medios_pago").RestrictOnDelete()
		table.String("medio_pago_nombre").Length(60).Default("").After("medio_pago_id")
		table.String("medio_pago_tipo").Length(10).Default("").After("medio_pago_nombre")
	}); err != nil {
		return err
	}
	return schema.Alter(ctx, "ventas", func(table *schema.Blueprint) {
		table.DropColumn("medio_pago")
	})
}
