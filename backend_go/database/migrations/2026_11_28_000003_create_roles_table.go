package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func createRolesTable(ctx context.Context) error {
	if err := schema.Create(ctx, "roles", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.String("nombre").Length(60)
		// Claves "modulo.accion" del paquete permisos.
		table.JSON("permisos")
		table.Timestamps()
		table.Unique("empresa_id", "nombre")
	}); err != nil {
		return err
	}
	return schema.Alter(ctx, "users", func(table *schema.Blueprint) {
		table.ForeignID("rol_id").Nullable().After("rol").References("roles").RestrictOnDelete()
	})
}
