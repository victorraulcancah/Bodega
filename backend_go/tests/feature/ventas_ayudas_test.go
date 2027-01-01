package feature_test

import (
	"fmt"
	"testing"
	"time"

	"go.laravel.com/db"
	"go.laravel.com/laraveltest"
	"go.laravel.com/model"
	"go.laravel.com/webtest"

	"app/models"
	"app/tests"
)

type json = map[string]any

type presentacionCreada struct {
	ID     int64  `json:"id"`
	Nombre string `json:"nombre"`
}

type productoCreado struct {
	ID             int64                `json:"id"`
	Presentaciones []presentacionCreada `json:"presentaciones"`
}

func (p productoCreado) id(nombre string) int64 {
	for _, x := range p.Presentaciones {
		if x.Nombre == nombre {
			return x.ID
		}
	}

	return 0
}

type data[T any] struct {
	Data T `json:"data"`
}

// tienda es una bodega abierta con arroz a granel y galletas ya en stock.
type tienda struct {
	t              *testing.T
	c              *laraveltest.Client
	empresa        models.Empresa
	dueno          *laraveltest.Client
	usuario        models.User
	categoria      int64
	arroz, galleta productoCreado
}

func abrirTienda(t *testing.T, opciones ...laraveltest.Option) *tienda {
	t.Helper()
	c := tests.New(t, opciones...)
	// Siempre al mediodía: SQLite guarda en UTC y de noche ya sería mañana.
	ahora := time.Now()
	c.TravelTo(time.Date(ahora.Year(), ahora.Month(), ahora.Day(), 12, 0, 0, 0, time.Local))
	empresa := bodega(t, c, -10, 30)
	u := usuario(t, c, &empresa, models.Dueno)
	s := &tienda{t: t, c: c, empresa: empresa, usuario: u, dueno: c.WithToken(token(t, c, u))}

	s.categoria = s.dueno.PostJSON("/api/clasificaciones", json{"tipo": "categoria", "nombre": "Abarrotes"}).
		AssertCreated().JSON[conID]().Data.ID
	s.arroz = s.producto("Arroz a granel", "kilogramo",
		presentacion("Kilo", 1, 4.2, false, ""),
		presentacion("¼ kg", 0.25, 1.2, false, ""),
		presentacion("½ kg", 0.5, 2.2, false, ""),
		presentacion("Saco 50 kg", 50, 185, true, ""),
	)
	s.galleta = s.producto("Galleta Soda", "unidad",
		presentacion("Unidad", 1, 0.8, false, "7750000000038"),
		presentacion("Caja x 48", 48, 34, true, "7750000000045"),
	)
	// Como si se hubieran comprado: 3 sacos a S/ 165 y 5 cajas a S/ 27.
	s.abastecer(s.arroz, 150, 3.3)
	s.abastecer(s.galleta, 240, 0.5625)

	return s
}

func presentacion(nombre string, factor, precio float64, compra bool, codigo string) json {
	p := json{
		"nombre": nombre, "factor": factor, "se_compra": compra, "se_vende": precio > 0,
		"precio_venta": precio, "codigo_barras": nil,
	}
	if codigo != "" {
		p["codigo_barras"] = codigo
	}

	return p
}

func (s *tienda) producto(nombre, unidad string, presentaciones ...json) productoCreado {
	s.t.Helper()

	return s.dueno.PostJSON("/api/productos", json{
		"nombre": nombre, "categoria_id": s.categoria, "unidad_base": unidad, "presentaciones": presentaciones,
	}).AssertCreated().JSON[data[productoCreado]]().Data
}

func (s *tienda) abastecer(p productoCreado, stock, costo float64) {
	s.t.Helper()
	_, err := db.Table("productos").WhereEq("id", p.ID).
		Update(s.c.Context(), db.Values{"stock": stock, "costo_promedio": costo})
	if err != nil {
		s.t.Fatal(err)
	}
}

func (s *tienda) stock(p productoCreado, esperado float64) {
	s.t.Helper()
	producto, err := model.Query[models.Producto]().Find(s.c.Context(), p.ID)
	if err != nil {
		s.t.Fatal(err)
	}
	if diferencia := producto.Stock - esperado; diferencia > 0.0001 || diferencia < -0.0001 {
		s.t.Fatalf("stock de %s: %v, se esperaba %v", producto.Nombre, producto.Stock, esperado)
	}
}

// medio es el id del medio de pago de la bodega.
func (s *tienda) medio(nombre string) int64 {
	s.t.Helper()
	lista := s.dueno.GetJSON("/api/medios-pago").AssertOK().JSON[data[[]models.MedioPago]]().Data
	for _, m := range lista {
		if m.Nombre == nombre {
			return m.ID
		}
	}
	s.t.Fatalf("no hay medio %q", nombre)

	return 0
}

// vender cobra con ese medio; en efectivo paga con 1000 si no se dice.
func (s *tienda) vender(medio string, extra json, lineas ...json) *webtest.Response {
	s.t.Helper()
	cuerpo := json{"medio_pago_id": s.medio(medio), "lineas": lineas}
	if medio == "Efectivo" {
		cuerpo["recibido"] = 1000
	}
	for clave, valor := range extra {
		cuerpo[clave] = valor
	}

	return s.dueno.PostJSON("/api/ventas", cuerpo)
}

func (s *tienda) cotizar(lineas ...json) *webtest.Response {
	return s.dueno.PostJSON("/api/ventas/cotizar", json{"lineas": lineas})
}

func linea(p productoCreado, presentacion string, cantidad float64) json {
	return json{"presentacion_id": p.id(presentacion), "cantidad": cantidad}
}

func suelto(p productoCreado, modo string, valor float64) json {
	return json{"producto_id": p.ID, "suelto": json{"modo": modo, "valor": valor}}
}

func con(l json, clave string, valor any) json {
	copia := json{clave: valor}
	for k, v := range l {
		if k != clave {
			copia[k] = v
		}
	}

	return copia
}

// empleado entra un vendedor con solo esos permisos.
func (s *tienda) empleado(rol string, permisos ...string) *laraveltest.Client {
	s.t.Helper()
	id := s.dueno.PostJSON("/api/roles", json{"nombre": rol, "permisos": permisos}).
		AssertCreated().JSON[conID]().Data.ID
	u := usuario(s.t, s.c, &s.empresa, models.Vendedor, func(u *models.User) { u.RolID = &id })

	return s.c.WithToken(token(s.t, s.c, u))
}

// otraTienda es el dueño de otra bodega.
func (s *tienda) otraTienda() *laraveltest.Client {
	s.t.Helper()
	empresa := bodega(s.t, s.c, -10, 30)

	return s.c.WithToken(token(s.t, s.c, usuario(s.t, s.c, &empresa, models.Dueno)))
}

func (s *tienda) abrirCaja(monto float64) int64 {
	s.t.Helper()

	return s.dueno.PostJSON("/api/caja/abrir", json{"monto_apertura": monto}).AssertCreated().JSON[conID]().Data.ID
}

func ruta(formato string, id int64) string { return fmt.Sprintf(formato, id) }

type ventaCreada struct {
	ID        int64  `json:"id"`
	ClienteID *int64 `json:"cliente_id"`
	Lineas    []struct {
		ID int64 `json:"id"`
	} `json:"lineas"`
}

func leerVenta(r *webtest.Response) ventaCreada { return r.JSON[data[ventaCreada]]().Data }

// limite pone la línea de crédito de un cliente.
func (s *tienda) limite(cliente int64, monto float64) {
	s.t.Helper()
	_, err := db.Table("contactos").WhereEq("id", cliente).Update(s.c.Context(), db.Values{"limite_credito": monto})
	if err != nil {
		s.t.Fatal(err)
	}
}
