package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func correccionesDeVentas(ctx context.Context) error {
	if err := schema.Alter(ctx, "movimientos", func(table *schema.Blueprint) {
		table.BigInteger("presentacion_id").Unsigned().Nullable().After("producto_id")
		table.Timestamp("reemplazado_el").Nullable()
	}); err != nil {
		return err
	}
	if err := schema.Alter(ctx, "cajas", func(table *schema.Blueprint) {
		// Lo cobrado en el turno tal como se cerró.
		table.JSON("cobros_cierre").Nullable()
	}); err != nil {
		return err
	}
	return schema.Create(ctx, "venta_cambios", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.ForeignID("venta_id").References("ventas").CascadeOnDelete()
		table.ForeignID("usuario_id").References("users")
		// Cómo estaba antes del cambio.
		table.JSON("antes")
		table.String("referencia_externa").Length(64).Nullable()
		table.Timestamp("fecha")
		table.Unique("empresa_id", "referencia_externa")
	})
}
