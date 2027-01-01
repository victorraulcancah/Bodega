package seeders

import (
	"context"
	"log/slog"

	"go.laravel.com/auth"
	"go.laravel.com/config"
	"go.laravel.com/date"
	"go.laravel.com/db"
	"go.laravel.com/hash"
	"go.laravel.com/model"
	"go.laravel.com/numeric"

	"app/compras"
	"app/mediospago"
	"app/models"
	"app/permisos"
	"app/planes"
	"app/services"
	"app/ventas"
)

const (
	correoDueno    = "dueno@bodega.test"
	correoVendedor = "vendedor@bodega.test"
)

// Una bodega de prueba con dueño, vendedor y tres productos, para desarrollar
// la app. No va en db:seed: se pide con `db:seed demo`, nunca en producción.
func demo(ctx context.Context) error {
	if config.From(ctx).App.Env == config.Production {
		slog.ErrorContext(ctx, "La bodega de prueba no se crea en producción.")

		return nil
	}
	password := services.From(ctx).DemoPassword
	if password == "" {
		slog.WarnContext(ctx, "Define DEMO_PASSWORD (o SUPERADMIN_PASSWORD) en el .env.")

		return nil
	}
	existe, err := model.Query[models.User]().WhereEq("email", correoDueno).Exists(ctx)
	if err != nil {
		return err
	}
	if existe {
		slog.InfoContext(ctx, "La bodega de prueba ya existe.")

		return nil
	}

	return db.Transaction(ctx, func(ctx context.Context) error {
		empresa := models.Empresa{Nombre: "Bodega de prueba", Plan: planes.Predeterminado, Estado: models.EmpresaActiva}
		if err := model.Create(ctx, &empresa); err != nil {
			return err
		}
		hoy := date.Today(ctx)
		if err := model.Create(ctx, &models.Suscripcion{
			EmpresaID: empresa.ID, FechaInicio: hoy, FechaFin: hoy.AddMonths(12), Monto: numeric.MustParse("0"),
		}); err != nil {
			return err
		}

		clave, err := hash.Make(ctx, password)
		if err != nil {
			return err
		}
		activo := true
		dueno := models.User{
			Name: "Dueño de prueba", Email: correoDueno, Password: clave, Rol: models.Dueno,
			EmpresaID: &empresa.ID, Activo: &activo,
		}
		if err := model.Create(ctx, &dueno); err != nil {
			return err
		}
		// El vendedor usa un rol, para verlo en «Roles y accesos».
		rol := models.RolBodega{
			EmpresaID: empresa.ID, Nombre: "Vendedor", Permisos: db.JSON[[]string]{V: permisos.SinRol()},
		}
		if err := model.Create(ctx, &rol); err != nil {
			return err
		}
		vendedor := models.User{
			Name: "Vendedor de prueba", Email: correoVendedor, Password: clave, Rol: models.Vendedor,
			EmpresaID: &empresa.ID, RolID: &rol.ID, Activo: &activo,
		}
		if err := model.Create(ctx, &vendedor); err != nil {
			return err
		}

		// Todo lo que sigue queda a nombre de esta bodega.
		return sembrar(auth.WithUser(ctx, &dueno), &dueno)
	})
}

func sembrar(ctx context.Context, dueno *models.User) error {
	empresa := *dueno.EmpresaID
	var fallo error
	clasificar := func(tipo, nombre string, padre *int64) *int64 {
		c := models.Clasificacion{EmpresaID: empresa, Tipo: tipo, Nombre: nombre, PadreID: padre}
		if fallo == nil {
			fallo = model.Create(ctx, &c)
		}

		return &c.ID
	}
	abarrotes := clasificar("categoria", "Abarrotes", nil)
	arroz := clasificar("categoria", "Arroz", abarrotes)
	clasificar("categoria", "Azúcar", abarrotes)
	galletas := clasificar("categoria", "Galletas", nil)
	saladas := clasificar("categoria", "Saladas", galletas)
	costeno := clasificar("marca", "Costeño", nil)
	extra := clasificar("marca", "Extra", costeno)
	sanJorge := clasificar("marca", "San Jorge", nil)
	soda := clasificar("marca", "Soda", sanJorge)

	// Los ids de las presentaciones, por producto y nombre.
	ids := map[string]int64{}
	producto := func(p models.Producto, presentaciones ...models.Presentacion) {
		p.EmpresaID, p.TipoIgv, p.Activo = empresa, "gravado", true
		if fallo == nil {
			fallo = model.Create(ctx, &p)
		}
		for _, x := range presentaciones {
			x.EmpresaID, x.ProductoID, x.SeVende = empresa, p.ID, true
			if x.CodigoSunat == "" {
				x.CodigoSunat = models.MedidaDe(p.UnidadBase).CodigoSunat
			}
			if fallo == nil {
				fallo = model.Create(ctx, &x)
			}
			ids[p.Nombre+"/"+x.Nombre] = x.ID
		}
	}
	forma := func(nombre string, factor, precio float64) models.Presentacion {
		return models.Presentacion{Nombre: nombre, Factor: factor, PrecioVenta: precio}
	}
	deCompra := func(p models.Presentacion, codigo, sunat string) models.Presentacion {
		p.SeCompra, p.CodigoSunat = true, sunat
		if codigo != "" {
			p.CodigoBarras = &codigo
		}

		return p
	}
	conCodigo := func(p models.Presentacion, codigo, sunat string) models.Presentacion {
		p.CodigoSunat = sunat
		if codigo != "" {
			p.CodigoBarras = &codigo
		}

		return p
	}

	const granel, bolsa, galleta = "Arroz Costeño a granel", "Arroz Costeño Extra bolsa 5 kg", "Galleta Soda San Jorge"
	deArroz := models.Producto{
		CategoriaID: abarrotes, SubcategoriaID: arroz, MarcaID: costeno, SubmarcaID: extra,
	}
	// A granel: se compra por saco y se vende por kilo o fracciones.
	suelto := deArroz
	suelto.Nombre, suelto.UnidadBase = granel, models.Kilogramo
	producto(suelto,
		forma("Kilo", 1, 4.2), forma("¼ kg", 0.25, 1.2), forma("½ kg", 0.5, 2.2),
		deCompra(forma("Arroba 11.5 kg", 11.5, 45), "", ""),
		deCompra(forma("½ quintal 23 kg", 23, 88), "", ""),
		deCompra(forma("Quintal 46 kg", 46, 172), "", ""),
		deCompra(forma("Saco 50 kg", 50, 185), "", "SA"),
	)
	// Ya empaquetado: se compra por fardo y se vende por bolsa.
	empaquetado := deArroz
	empaquetado.Nombre, empaquetado.UnidadBase = bolsa, models.Unidad
	producto(empaquetado,
		conCodigo(forma("Unidad", 1, 24.9), "7750000000014", ""),
		deCompra(forma("Fardo x 10", 10, 235), "7750000000021", "BE"),
	)
	// Galletas: por paquete, six pack o caja.
	producto(models.Producto{
		Nombre: galleta, UnidadBase: models.Unidad,
		CategoriaID: galletas, SubcategoriaID: saladas, MarcaID: sanJorge, SubmarcaID: soda,
	},
		conCodigo(forma("Unidad", 1, 0.8), "7750000000038", ""),
		conCodigo(forma("Six pack", 6, 4.5), "", "PK"),
		deCompra(forma("Caja x 48", 48, 34), "7750000000045", "BX"),
	)
	if fallo != nil {
		return fallo
	}

	if err := mediospago.AsegurarPredeterminados(ctx, empresa); err != nil {
		return err
	}
	yape, err := model.Query[models.MedioPago]().WhereEq("empresa_id", empresa).WhereEq("nombre", "Yape").First(ctx)
	if err != nil {
		return err
	}

	costo := func(v float64) *float64 { return &v }
	if _, _, err := compras.Registrar(ctx, dueno, compras.Nueva{Lineas: []compras.Linea{
		{PresentacionID: ids[granel+"/Saco 50 kg"], Cantidad: 3, CostoUnitario: costo(165)},
		{PresentacionID: ids[bolsa+"/Fardo x 10"], Cantidad: 4, CostoUnitario: costo(220)},
		{PresentacionID: ids[galleta+"/Caja x 48"], Cantidad: 5, CostoUnitario: costo(27)},
	}}); err != nil {
		return err
	}

	linea := func(clave string, cantidad float64) ventas.Linea {
		id := ids[clave]

		return ventas.Linea{PresentacionID: &id, Cantidad: &cantidad}
	}
	_, _, err = ventas.Registrar(ctx, dueno, ventas.Nueva{
		Pago: ventas.Pago{MedioPagoID: yape.ID},
		Lineas: []ventas.Linea{
			linea(granel+"/Kilo", 12.5), linea(bolsa+"/Unidad", 3), linea(galleta+"/Six pack", 4),
		},
	})

	return err
}
