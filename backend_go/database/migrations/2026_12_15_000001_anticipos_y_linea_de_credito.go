package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func anticiposYLineaDeCredito(ctx context.Context) error {
	if err := schema.Alter(ctx, "contactos", func(table *schema.Blueprint) {
		// Cuánto se le puede fiar. Nulo: sin tope.
		table.Decimal("limite_credito", 12, 2).Nullable().After("direccion")
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "anticipos", func(table *schema.Blueprint) {
		// En negativo: se le devolvió.
		table.ID()
		table.ForeignID("empresa_id").References("empresas").RestrictOnDelete()
		table.ForeignID("cliente_id").References("contactos").RestrictOnDelete()
		table.Decimal("monto", 12, 2)
		table.ForeignID("medio_pago_id").Nullable().References("medios_pago").NullOnDelete()
		table.String("medio_pago_nombre").Length(60)
		table.String("medio_pago_tipo").Length(10)
		table.ForeignID("caja_movimiento_id").Nullable().References("caja_movimientos").NullOnDelete()
		table.ForeignID("usuario_id").Nullable().References("users").NullOnDelete()
		table.DateTime("fecha")
		table.String("referencia_externa").Length(64).Nullable()
		table.Index("empresa_id", "cliente_id")
		table.Index("empresa_id", "referencia_externa")
	}); err != nil {
		return err
	}
	return schema.Alter(ctx, "abonos", func(table *schema.Blueprint) {
		// El cobro que no trajo dinero: salió de un anticipo.
		table.Boolean("de_anticipo").Default(false).After("medio_pago_tipo")
	})
}
