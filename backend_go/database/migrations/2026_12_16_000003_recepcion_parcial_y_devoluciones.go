package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func recepcionParcialYDevoluciones(ctx context.Context) error {
	return schema.Alter(ctx, "compras", func(table *schema.Blueprint) {
		table.JSON("recepciones").Nullable()
		table.JSON("no_llego").Nullable()
		table.JSON("devoluciones").Nullable()
	})
}
