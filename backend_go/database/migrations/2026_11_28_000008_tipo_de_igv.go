package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func tipoDeIgv(ctx context.Context) error {
	if err := schema.Alter(ctx, "productos", func(table *schema.Blueprint) {
		// gravado, exonerado o inafecto.
		table.String("tipo_igv").Length(10).Default("gravado").After("unidad_base")
	}); err != nil {
		return err
	}
	return schema.Alter(ctx, "movimientos", func(table *schema.Blueprint) {
		table.String("tipo_igv").Length(10).Nullable().After("codigo_sunat")
	})
}
