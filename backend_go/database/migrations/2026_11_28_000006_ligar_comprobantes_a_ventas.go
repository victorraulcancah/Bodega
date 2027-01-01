package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func ligarComprobantesAVentas(ctx context.Context) error {
	if err := schema.Alter(ctx, "comprobantes", func(table *schema.Blueprint) {
		table.ForeignID("venta_id").Nullable().After("usuario_id").References("ventas").RestrictOnDelete()
	}); err != nil {
		return err
	}
	return schema.Alter(ctx, "movimientos", func(table *schema.Blueprint) {
		table.String("codigo_sunat").Length(5).Nullable().After("presentacion_nombre")
	})
}
