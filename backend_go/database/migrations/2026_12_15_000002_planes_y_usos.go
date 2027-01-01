package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func planesYUsos(ctx context.Context) error {
	if err := schema.Alter(ctx, "empresas", func(table *schema.Blueprint) {
		table.String("plan").Length(20).Default("minimarket").After("direccion").Index()
	}); err != nil {
		return err
	}
	return schema.Create(ctx, "usos_plan", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.String("clave").Length(30)
		table.Char("periodo").Length(7)
		table.Integer("cantidad").Unsigned().Default(0)
		table.Timestamps()
		table.Unique("empresa_id", "clave", "periodo")
	})
}
