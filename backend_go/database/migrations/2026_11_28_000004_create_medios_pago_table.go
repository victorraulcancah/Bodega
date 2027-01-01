package migrations

import (
	"context"
	"time"

	"go.laravel.com/db"
	"go.laravel.com/schema"
)

func createMediosPagoTable(ctx context.Context) error {
	if err := schema.Create(ctx, "medios_pago", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.String("nombre").Length(60)
		// efectivo, digital o credito: define cómo se cobra.
		table.String("tipo").Length(10)
		table.String("detalle").Length(150).Nullable()
		table.Boolean("activo").Default(true)
		table.Timestamps()
		table.Unique("empresa_id", "nombre")
	}); err != nil {
		return err
	}
	if err := schema.Alter(ctx, "ventas", func(table *schema.Blueprint) {
		table.ForeignID("medio_pago_id").Nullable().After("fecha").References("medios_pago").RestrictOnDelete()
		table.String("medio_pago_nombre").Length(60).Default("").After("medio_pago_id")
		table.String("medio_pago_tipo").Length(10).Default("").After("medio_pago_nombre")
	}); err != nil {
		return err
	}
	if err := convertirVentas(ctx); err != nil {
		return err
	}
	return schema.Alter(ctx, "ventas", func(table *schema.Blueprint) {
		table.DropColumn("medio_pago")
	})
}

// Las ventas ya hechas pasan a apuntar a los medios iniciales de su bodega.
func convertirVentas(ctx context.Context) error {
	empresas, err := db.Table("ventas").Distinct().Pluck[int64](ctx, "empresa_id")
	if err != nil {
		return err
	}
	iniciales := []struct{ anterior, nombre, tipo string }{
		{"efectivo", "Efectivo", "efectivo"},
		{"yape", "Yape", "digital"},
		{"plin", "Plin", "digital"},
		{"fiado", "Fiado", "credito"},
	}
	for _, empresa := range empresas {
		for _, medio := range iniciales {
			ahora := time.Now()
			id, err := db.Table("medios_pago").InsertGetID(ctx, db.Values{
				"empresa_id": empresa, "nombre": medio.nombre, "tipo": medio.tipo,
				"created_at": ahora, "updated_at": ahora,
			})
			if err != nil {
				return err
			}
			_, err = db.Table("ventas").WhereEq("empresa_id", empresa).WhereEq("medio_pago", medio.anterior).
				Update(ctx, db.Values{"medio_pago_id": id, "medio_pago_nombre": medio.nombre, "medio_pago_tipo": medio.tipo})
			if err != nil {
				return err
			}
		}
	}

	return nil
}
