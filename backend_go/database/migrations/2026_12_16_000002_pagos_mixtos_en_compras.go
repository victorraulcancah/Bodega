package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func pagosMixtosEnCompras(ctx context.Context) error {
	return schema.Alter(ctx, "compras", func(table *schema.Blueprint) {
		table.JSON("pagos").Nullable()
	})
}
