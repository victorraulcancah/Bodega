package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func createEmpresasTable(ctx context.Context) error {
	return schema.Create(ctx, "empresas", func(table *schema.Blueprint) {
		table.ID()
		table.String("nombre").Length(150)
		table.String("ruc").Length(11).Nullable().Unique()
		table.String("telefono").Length(20).Nullable()
		table.String("direccion").Nullable()
		table.String("estado").Length(20).Default("activa").Index()
		table.Timestamps()
	})
}
