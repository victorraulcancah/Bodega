package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func createInventarioYVentasTables(ctx context.Context) error {
	if err := schema.Create(ctx, "clasificaciones", func(table *schema.Blueprint) {
		// Marcas y categorías, cada una con sus hijas.
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.String("tipo").Length(10)
		table.ForeignID("padre_id").Nullable().References("clasificaciones").CascadeOnDelete()
		table.String("nombre").Length(80)
		table.Timestamps()
		table.Index("empresa_id", "tipo", "padre_id")
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "productos", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.String("nombre").Length(150)
		table.ForeignID("categoria_id").References("clasificaciones").RestrictOnDelete()
		table.ForeignID("subcategoria_id").Nullable().References("clasificaciones").RestrictOnDelete()
		table.ForeignID("marca_id").Nullable().References("clasificaciones").RestrictOnDelete()
		table.ForeignID("submarca_id").Nullable().References("clasificaciones").RestrictOnDelete()
		// La unidad más pequeña que se vende: en ella se lleva el stock.
		table.String("unidad_base").Length(12)
		table.Decimal("stock", 14, 3).Default(0)
		// Costo promedio ponderado de una unidad base.
		table.Decimal("costo_promedio", 14, 6).Default(0)
		table.Timestamps()
		table.Unique("empresa_id", "nombre")
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "presentaciones", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		table.ForeignID("producto_id").References("productos").CascadeOnDelete()
		table.String("nombre").Length(60)
		table.String("codigo_sunat").Length(5).Default("NIU")
		// Cuántas unidades base contiene: 50 para un saco de 50 kg.
		table.Decimal("factor", 12, 3)
		table.Boolean("se_compra").Default(false)
		table.Boolean("se_vende").Default(true)
		table.Decimal("precio_venta", 12, 2).Default(0)
		table.String("codigo_barras").Length(64).Nullable()
		table.Timestamps()
		table.Unique("empresa_id", "codigo_barras")
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "compras", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").RestrictOnDelete()
		table.ForeignID("usuario_id").Nullable().References("users").NullOnDelete()
		table.DateTime("fecha")
		table.Decimal("total", 12, 2)
		table.String("referencia_externa").Length(64).Nullable()
		table.Timestamps()
		table.Unique("empresa_id", "referencia_externa")
		table.Index("empresa_id", "fecha")
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "ventas", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").RestrictOnDelete()
		table.ForeignID("usuario_id").Nullable().References("users").NullOnDelete()
		// Correlativo de la nota de venta dentro de la bodega.
		table.Integer("numero").Unsigned()
		table.DateTime("fecha")
		table.String("medio_pago").Length(10)
		table.Decimal("recibido", 12, 2).Nullable()
		table.Decimal("vuelto", 12, 2).Default(0)
		// Quién debe, en las ventas fiadas.
		table.String("cliente").Length(150).Nullable()
		table.Decimal("total", 12, 2)
		table.Decimal("ganancia", 12, 2)
		table.String("referencia_externa").Length(64).Nullable()
		table.Timestamps()
		table.Unique("empresa_id", "numero")
		table.Unique("empresa_id", "referencia_externa")
		table.Index("empresa_id", "fecha")
	}); err != nil {
		return err
	}
	return schema.Create(ctx, "movimientos", func(table *schema.Blueprint) {
		// El kardex: las líneas de una compra o de una venta son sus movimientos.
		table.ID()
		table.ForeignID("empresa_id").References("empresas").RestrictOnDelete()
		table.ForeignID("producto_id").References("productos").RestrictOnDelete()
		table.ForeignID("usuario_id").Nullable().References("users").NullOnDelete()
		table.ForeignID("compra_id").Nullable().References("compras").CascadeOnDelete()
		table.ForeignID("venta_id").Nullable().References("ventas").CascadeOnDelete()
		table.String("tipo").Length(10)
		table.DateTime("fecha")
		// Los nombres se copian: si luego cambian, lo ya hecho no cambia.
		table.String("producto_nombre").Length(150)
		table.String("presentacion_nombre").Length(60)
		table.Decimal("cantidad", 14, 3)
		table.Decimal("unidades_base", 14, 3)
		table.Decimal("importe", 12, 2)
		table.Decimal("ganancia", 12, 2).Nullable()
		table.Decimal("stock_resultante", 14, 3)
		table.Boolean("suelto").Default(false)
		table.Index("empresa_id", "producto_id", "id")
	})
}
