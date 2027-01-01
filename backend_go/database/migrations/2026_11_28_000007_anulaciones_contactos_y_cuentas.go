package migrations

import (
	"context"
	"database/sql"
	"errors"
	"strings"
	"time"

	"go.laravel.com/db"
	"go.laravel.com/schema"
)

func anulacionesContactosYCuentas(ctx context.Context) error {
	if err := schema.Create(ctx, "contactos", func(table *schema.Blueprint) {
		// Clientes y proveedores de cada bodega.
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.String("tipo").Length(10)
		table.String("nombre").Length(150)
		table.String("documento").Length(15).Nullable()
		table.String("telefono").Length(20).Nullable()
		table.String("direccion").Nullable()
		// Con historial no se borra: se oculta.
		table.Boolean("activo").Default(true)
		table.Timestamps()
		table.Unique("empresa_id", "tipo", "documento")
		table.Index("empresa_id", "tipo", "nombre")
	}); err != nil {
		return err
	}
	if err := schema.Alter(ctx, "productos", func(table *schema.Blueprint) {
		table.Boolean("activo").Default(true).After("costo_promedio")
	}); err != nil {
		return err
	}
	if err := schema.Alter(ctx, "ventas", func(table *schema.Blueprint) {
		table.ForeignID("cliente_id").Nullable().After("cliente").References("contactos").NullOnDelete()
		table.DateTime("anulada_el").Nullable()
		table.ForeignID("anulada_por").Nullable().References("users").NullOnDelete()
		table.String("motivo_anulacion").Length(150).Nullable()
	}); err != nil {
		return err
	}
	if err := schema.Alter(ctx, "compras", func(table *schema.Blueprint) {
		table.ForeignID("proveedor_id").Nullable().After("usuario_id").References("contactos").NullOnDelete()
		table.DateTime("anulada_el").Nullable()
		table.ForeignID("anulada_por").Nullable().References("users").NullOnDelete()
		table.String("motivo_anulacion").Length(150).Nullable()
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "deudas", func(table *schema.Blueprint) {
		// Lo que la bodega debe.
		table.ID()
		table.ForeignID("empresa_id").References("empresas").RestrictOnDelete()
		table.ForeignID("proveedor_id").References("contactos").RestrictOnDelete()
		table.ForeignID("compra_id").Nullable().References("compras").CascadeOnDelete()
		table.ForeignID("usuario_id").Nullable().References("users").NullOnDelete()
		table.String("concepto").Length(150)
		table.Decimal("monto", 12, 2)
		table.DateTime("fecha")
		table.Date("vence").Nullable()
		table.DateTime("anulada_el").Nullable()
		table.Timestamps()
		table.Index("empresa_id", "proveedor_id")
	}); err != nil {
		return err
	}
	if err := schema.Alter(ctx, "caja_movimientos", func(table *schema.Blueprint) {
		// Los que anota el sistema no se anulan a mano.
		table.Boolean("automatico").Default(false)
		table.DateTime("anulado_el").Nullable()
		table.ForeignID("anulado_por").Nullable().References("users").NullOnDelete()
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "abonos", func(table *schema.Blueprint) {
		// Pagos a cuenta: cobros de lo fiado y pagos a proveedores.
		table.ID()
		table.ForeignID("empresa_id").References("empresas").RestrictOnDelete()
		table.String("tipo").Length(6)
		table.ForeignID("venta_id").Nullable().References("ventas").CascadeOnDelete()
		table.ForeignID("deuda_id").Nullable().References("deudas").CascadeOnDelete()
		table.Decimal("monto", 12, 2)
		table.ForeignID("medio_pago_id").Nullable().References("medios_pago").NullOnDelete()
		table.String("medio_pago_nombre").Length(60)
		table.String("medio_pago_tipo").Length(10)
		table.ForeignID("caja_movimiento_id").Nullable().References("caja_movimientos").NullOnDelete()
		table.ForeignID("usuario_id").Nullable().References("users").NullOnDelete()
		table.DateTime("fecha")
		table.String("referencia_externa").Length(64).Nullable()
		table.DateTime("anulado_el").Nullable()
		table.ForeignID("anulado_por").Nullable().References("users").NullOnDelete()
		table.Index("empresa_id", "referencia_externa")
	}); err != nil {
		return err
	}
	if err := schema.Alter(ctx, "movimientos", func(table *schema.Blueprint) {
		table.String("tipo").Length(20).Change()
		table.String("motivo").Length(150).Nullable().After("suelto")
	}); err != nil {
		return err
	}

	return anotarClientesDeLoFiado(ctx)
}

// Lo ya fiado pasa a tener su cliente, para poder cobrarlo.
func anotarClientesDeLoFiado(ctx context.Context) error {
	type fiado struct {
		EmpresaID int64
		Cliente   string
	}
	fiados, err := db.Table("ventas").Select("empresa_id", "cliente").
		WhereEq("medio_pago_tipo", "credito").WhereNotNull("cliente").Distinct().Get[fiado](ctx)
	if err != nil {
		return err
	}
	for _, f := range fiados {
		nombre := strings.TrimSpace(f.Cliente)
		id, err := db.Table("contactos").WhereEq("empresa_id", f.EmpresaID).WhereEq("tipo", "cliente").
			WhereEq("nombre", nombre).Value[int64](ctx, "id")
		if errors.Is(err, sql.ErrNoRows) {
			ahora := time.Now()
			id, err = db.Table("contactos").InsertGetID(ctx, db.Values{
				"empresa_id": f.EmpresaID, "tipo": "cliente", "nombre": nombre,
				"created_at": ahora, "updated_at": ahora,
			})
		}
		if err != nil {
			return err
		}
		_, err = db.Table("ventas").WhereEq("empresa_id", f.EmpresaID).WhereEq("medio_pago_tipo", "credito").
			WhereEq("cliente", f.Cliente).Update(ctx, db.Values{"cliente_id": id})
		if err != nil {
			return err
		}
	}

	return nil
}
