package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func pagoYRecepcionDeCompras(ctx context.Context) error {
	return schema.Alter(ctx, "compras", func(table *schema.Blueprint) {
		table.ForeignID("medio_pago_id").Nullable().References("medios_pago").NullOnDelete()
		table.String("medio_pago_nombre").Length(60).Nullable()
		table.String("medio_pago_tipo").Length(10).Nullable()
		table.ForeignID("caja_movimiento_id").Nullable().References("caja_movimientos").NullOnDelete()
		table.JSON("por_recibir").Nullable()
		table.DateTime("recibida_el").Nullable()
	})
}
