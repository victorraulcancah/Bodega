package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func addEmpresaFieldsToUsersTable(ctx context.Context) error {
	return schema.Alter(ctx, "users", func(table *schema.Blueprint) {
		// Nulo solo para el superadministrador, que no pertenece a ninguna empresa.
		table.ForeignID("empresa_id").Nullable().After("id").References("empresas").RestrictOnDelete()
		table.String("rol").Length(20).Default("vendedor").After("password")
		table.Boolean("activo").Default(true).After("rol")
	})
}
