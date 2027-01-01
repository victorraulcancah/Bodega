package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func createSuscripcionesTable(ctx context.Context) error {
	return schema.Create(ctx, "suscripciones", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.Date("fecha_inicio")
		table.Date("fecha_fin")
		table.Decimal("monto", 10, 2).Default(0)
		table.String("observacion").Nullable()
		table.Timestamps()
		table.Index("empresa_id", "fecha_fin")
	})
}
