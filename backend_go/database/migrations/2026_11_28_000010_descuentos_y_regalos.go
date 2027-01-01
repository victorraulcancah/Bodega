package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func descuentosYRegalos(ctx context.Context) error {
	return schema.Alter(ctx, "movimientos", func(table *schema.Blueprint) {
		table.Decimal("descuento", 12, 2).Default(0)
		table.Boolean("regalo").Default(false)
	})
}
