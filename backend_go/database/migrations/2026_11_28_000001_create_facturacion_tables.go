package migrations

import (
	"context"

	"go.laravel.com/schema"
)

func createFacturacionTables(ctx context.Context) error {
	if err := schema.Create(ctx, "configuraciones_sunat", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").Unique().References("empresas").CascadeOnDelete()
		table.String("razon_social").Length(150)
		table.String("nombre_comercial").Length(150).Nullable()
		table.String("direccion")
		table.String("ubigeo").Length(6)
		table.String("departamento").Length(60)
		table.String("provincia").Length(60)
		table.String("distrito").Length(60)
		// Cifrados con APP_KEY de Laravel.
		table.Text("usuario_sol")
		table.Text("clave_sol")
		table.LongText("certificado")
		table.String("certificado_titular").Nullable()
		table.Date("certificado_vence")
		table.String("certificado_huella").Length(64)
		table.String("entorno").Length(12).Default("beta")
		table.Timestamps()
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "series", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").CascadeOnDelete()
		// Pruebas y producción numeran por separado.
		table.String("entorno").Length(12)
		table.Char("tipo_doc").Length(2)
		table.Char("serie").Length(4)
		table.Integer("ultimo_numero").Unsigned().Default(0)
		table.Timestamps()
		table.Unique("empresa_id", "entorno", "serie")
	}); err != nil {
		return err
	}
	if err := schema.Create(ctx, "comprobantes", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("empresa_id").References("empresas").RestrictOnDelete()
		table.ForeignID("usuario_id").Nullable().References("users").NullOnDelete()
		table.String("entorno").Length(12)
		table.Char("tipo_doc").Length(2)
		table.Char("serie").Length(4)
		table.Integer("numero").Unsigned()
		table.DateTime("fecha_emision")
		table.Char("moneda").Length(3).Default("PEN")
		table.Char("cliente_tipo_doc").Length(1)
		table.String("cliente_num_doc").Length(15)
		table.String("cliente_nombre").Length(150)
		table.String("cliente_direccion").Nullable()
		table.Decimal("op_gravadas", 12, 2).Default(0)
		table.Decimal("op_exoneradas", 12, 2).Default(0)
		table.Decimal("op_inafectas", 12, 2).Default(0)
		table.Decimal("op_gratuitas", 12, 2).Default(0)
		table.Decimal("igv_gratuitas", 12, 2).Default(0)
		table.Decimal("igv", 12, 2).Default(0)
		table.Decimal("total", 12, 2)
		table.String("forma_pago").Length(10).Default("contado")
		table.JSON("cuotas").Nullable()
		// Solo en notas de crédito y débito.
		table.ForeignID("afectado_id").Nullable().References("comprobantes").RestrictOnDelete()
		table.Char("motivo_codigo").Length(2).Nullable()
		table.String("motivo_descripcion").Nullable()
		// Identificador que envía la app para no emitir dos veces si reintenta.
		table.String("referencia_externa").Length(64).Nullable()
		table.String("nombre_archivo").Length(60).Nullable()
		table.String("hash").Length(100).Nullable()
		table.LongText("xml").Nullable()
		table.String("estado").Length(12).Default("pendiente")
		table.String("sunat_codigo").Length(20).Nullable()
		table.Text("sunat_mensaje").Nullable()
		table.JSON("sunat_notas").Nullable()
		table.LongText("cdr").Nullable()
		table.Timestamp("enviado_at").Nullable()
		table.Timestamps()
		table.Unique("empresa_id", "entorno", "serie", "numero")
		table.Unique("empresa_id", "referencia_externa")
		table.Index("empresa_id", "fecha_emision")
		table.Index("empresa_id", "estado")
	}); err != nil {
		return err
	}
	return schema.Create(ctx, "comprobante_detalles", func(table *schema.Blueprint) {
		table.ID()
		table.ForeignID("comprobante_id").References("comprobantes").CascadeOnDelete()
		table.String("codigo").Length(30).Nullable()
		table.String("descripcion").Length(250)
		table.String("unidad").Length(5).Default("NIU")
		table.Decimal("cantidad", 12, 3)
		table.Decimal("precio_unitario", 14, 6).Default(0)
		table.Decimal("valor_unitario", 18, 10).Default(0)
		table.Decimal("valor_gratuito", 14, 6).Nullable()
		table.Char("afectacion").Length(2)
		table.Decimal("base", 12, 2)
		table.Decimal("igv", 12, 2)
		table.Decimal("total", 12, 2)
	})
}
