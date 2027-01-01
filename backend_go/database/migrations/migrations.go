// Package migrations arma la base completa. Conserva los nombres originales: en
// una base que ya existe figuran como aplicadas y no se vuelven a correr.
package migrations

import (
	"go.laravel.com/cache"
	"go.laravel.com/db"
	"go.laravel.com/queue"
)

var All = []db.Migration{
	{Name: "0001_01_01_000000_create_users_table", Run: createUsersTable},
	{Name: "0001_01_01_000001_create_cache_table", Run: cache.CreateTables},
	{Name: "0001_01_01_000002_create_jobs_table", Run: queue.CreateTables},
	{Name: "2026_11_27_220000_create_empresas_table", Run: createEmpresasTable},
	{Name: "2026_11_27_220001_create_suscripciones_table", Run: createSuscripcionesTable},
	{Name: "2026_11_27_220002_add_empresa_fields_to_users_table", Run: addEmpresaFieldsToUsersTable},
	{Name: "2026_11_28_000001_create_facturacion_tables", Run: createFacturacionTables},
	{Name: "2026_11_28_000002_create_inventario_y_ventas_tables", Run: createInventarioYVentasTables},
	{Name: "2026_11_28_000003_create_roles_table", Run: createRolesTable},
	{Name: "2026_11_28_000004_create_medios_pago_table", Run: createMediosPagoTable},
	{Name: "2026_11_28_000005_create_caja_tables", Run: createCajaTables},
	{Name: "2026_11_28_000006_ligar_comprobantes_a_ventas", Run: ligarComprobantesAVentas},
	{Name: "2026_11_28_000007_anulaciones_contactos_y_cuentas", Run: anulacionesContactosYCuentas},
	{Name: "2026_11_28_000008_tipo_de_igv", Run: tipoDeIgv},
	{Name: "2026_11_28_000009_correcciones_de_ventas", Run: correccionesDeVentas},
	{Name: "2026_11_28_000010_descuentos_y_regalos", Run: descuentosYRegalos},
	{Name: "2026_12_15_000001_anticipos_y_linea_de_credito", Run: anticiposYLineaDeCredito},
	{Name: "2026_12_15_000002_planes_y_usos", Run: planesYUsos},
	{Name: "2026_12_16_000001_pago_y_recepcion_de_compras", Run: pagoYRecepcionDeCompras},
	{Name: "2026_12_16_000002_pagos_mixtos_en_compras", Run: pagosMixtosEnCompras},
	{Name: "2026_12_16_000003_recepcion_parcial_y_devoluciones", Run: recepcionParcialYDevoluciones},
	{Name: "2026_12_31_000001_create_go_cache_tables", Run: createGoCacheTables},
}
