package feature_test

import (
	"net/url"
	"slices"
	"strings"
	"testing"
	"time"

	"app/models"

	"go.laravel.com/date"
	"go.laravel.com/laraveltest"
)

type contestado struct {
	Texto       string   `json:"texto"`
	Sugerencias []string `json:"sugerencias"`
	Ir          *string  `json:"ir"`
	Muestrame   *string  `json:"muestrame"`
}

type asistido struct {
	*tienda
	azucar    productoCreado
	proveedor int64
}

// Se compraron 100 kg de azúcar y Rosa se llevó 10 fiados.
func abrirAsistido(t *testing.T) asistido {
	s := abrirTienda(t)
	a := asistido{tienda: s}
	a.azucar = s.producto("Azúcar rubia", "kilogramo", presentacion("Kilo", 1, 4.5, true, ""))
	a.proveedor = s.dueno.PostJSON("/api/proveedores", json{"nombre": "Distribuidora Norte"}).
		AssertCreated().JSON[conID]().Data.ID
	s.dueno.PostJSON("/api/compras", json{"proveedor_id": a.proveedor, "lineas": []json{
		{"presentacion_id": a.azucar.id("Kilo"), "cantidad": 100, "costo_unitario": 3},
	}}).AssertCreated()
	rosa := s.dueno.PostJSON("/api/clientes", json{"nombre": "Rosa Quispe"}).AssertCreated().JSON[conID]().Data.ID
	s.vender("Fiado", json{"cliente_id": rosa}, linea(a.azucar, "Kilo", 10)).AssertCreated()

	return a
}

func preguntar(c *laraveltest.Client, pregunta, anterior, pantalla string) contestado {
	q := url.Values{"pregunta": {pregunta}, "anterior": {anterior}, "pantalla": {pantalla}}

	return c.GetJSON("/api/asistente?" + q.Encode()).AssertOK().JSON[data[contestado]]().Data
}

// dice comprueba que la respuesta a la pregunta contiene todo eso.
func (a asistido) dice(c *laraveltest.Client, pregunta string, partes ...string) {
	a.t.Helper()
	texto := preguntar(c, pregunta, "", "").Texto
	for _, parte := range partes {
		if !strings.Contains(texto, parte) {
			a.t.Errorf("a «%s» contestó %q, sin %q", pregunta, texto, parte)
		}
	}
}

func TestElAsistenteContestaComoVaLaBodega(t *testing.T) {
	a := abrirAsistido(t)

	if s := preguntar(a.dueno, "", "", "").Sugerencias; s[0] != "Ventas de hoy" || !slices.Contains(s, "¿Qué puedes hacer?") {
		t.Errorf("sugerencias: %v", s)
	}
	if s := preguntar(a.dueno, "", "", "caja").Sugerencias; s[0] != "¿Cuánto hay en caja?" {
		t.Errorf("sugerencias en caja: %v", s)
	}
	a.dice(a.dueno, "Ventas de hoy", "Vendiste **S/ 45.00** hoy, en 1 venta", "Ganancia: **S/ 15.00**")
	a.dice(a.dueno, "¿cuánto vendí ayer?", "No hay ventas ayer")
	a.dice(a.dueno, "ventas de este mes", "este mes")
	a.dice(a.dueno, "¿Cuánto gané hoy?", "Ganaste **S/ 15.00** hoy")
	a.dice(a.dueno, "Lo más vendido", "1. Azúcar rubia")
	a.dice(a.dueno, "¿Quién me debe?", "Rosa Quispe: S/ 45.00")
	a.dice(a.dueno, "cuanto me debe rosa", "Te deben **S/ 45.00**")
	a.dice(a.dueno, "cuanto me debe pedro", "No encontré")
	a.dice(a.dueno, "¿A quién le debo?", "No le debes nada")
	a.dice(a.dueno, "¿Cuánto hay en caja?", "**cerrada**")
	a.dice(a.dueno, "precio del azucar", "**Azúcar rubia**", "Hay: 90 kg", "S/ 4.50")
	a.dice(a.dueno, "azucar", "**Azúcar rubia**")
	a.dice(a.dueno, "Compras de hoy", "Distribuidora Norte: S/ 300.00")
	a.dice(a.dueno, "Compras por recibir", "No tienes compras pendientes")
	a.dice(a.dueno, "Alertas del negocio", "La caja está cerrada", "Te deben **S/ 45.00**")
	a.dice(a.dueno, "Boletas pendientes con SUNAT", "Todo al día con SUNAT")
	a.dice(a.dueno, "¿Qué puedes hacer?", "Esto me puedes preguntar")
	a.dice(a.dueno, "xyzw qwerty asdf zxcv", "No te entend")

	// Cuando falta el nombre lo pide, y la siguiente respuesta lo completa.
	for pregunta, seguida := range map[string][2]string{
		"Precio de un producto":   {"rubia", "**Azúcar rubia**"},
		"¿Qué compró un cliente?": {"rosa", "Lo último que compró **Rosa Quispe**"},
	} {
		pide := preguntar(a.dueno, pregunta, "", "").Texto
		if texto := preguntar(a.dueno, seguida[0], pide, "").Texto; !strings.Contains(texto, seguida[1]) {
			t.Errorf("después de %q contestó %q", pide, texto)
		}
	}
	a.dice(a.dueno, "que compro rosa ayer", "no compró nada ayer")

	a.producto("Fideos", "unidad", presentacion("Unidad", 1, 3, true, ""))
	a.dice(a.dueno, "Productos sin stock", "**1** producto sin stock", "- Fideos")
	a.abrirCaja(50)
	a.dice(a.dueno, "cuanto hay en caja", "**S/ 50.00** en efectivo")
	a.dueno.PostJSON("/api/compras", json{"proveedor_id": a.proveedor, "por_recibir": true, "lineas": []json{
		{"presentacion_id": a.azucar.id("Kilo"), "cantidad": 5, "costo_unitario": 3},
	}}).AssertCreated()
	a.dice(a.dueno, "Compras por recibir", "**1** compra por recibir")

	otra := a.otraTienda()
	a.dice(otra, "Ventas de hoy", "No hay ventas hoy")
	a.dice(otra, "¿Quién me debe?", "Nadie te debe nada")
	a.dice(otra, "precio del azucar", "No encontré")
}

func TestElAsistenteAvisaLoVencido(t *testing.T) {
	a := abrirAsistido(t)
	vence := date.Of(time.Now()).AddDays(2)
	a.dueno.PostJSON("/api/cuentas-por-pagar/deudas", json{
		"proveedor_id": a.proveedor, "concepto": "Gaseosas", "monto": 80, "vence": vence.String(),
	}).AssertCreated()
	a.dice(a.dueno, "a quien le debo", "Distribuidora Norte: S/ 80.00")
	a.dice(a.dueno, "Deudas vencidas", "ninguna deuda vencida")

	a.c.Travel(5 * 24 * time.Hour)
	dueno := a.c.WithToken(token(t, a.c, a.usuario))
	a.dice(dueno, "Deudas vencidas", "venció el "+vence.Format("02/01"))
}

func TestElAsistenteExplicaComoSeHace(t *testing.T) {
	a := abrirAsistido(t)

	abrir := preguntar(a.dueno, "¿Cómo abro la caja?", "", "")
	if abrir.Ir == nil || *abrir.Ir != "caja" || !strings.Contains(abrir.Texto, "Abrir la caja") {
		t.Errorf("guía de la caja: %+v", abrir)
	}
	a.dice(a.dueno, "como vendo fiado", "**Vender fiado**")
	a.dice(a.dueno, "como compro al credito", "**Comprar al crédito**")
	a.dice(a.dueno, "que hago si el proveedor no trajo todo, como hago", "**Si el proveedor no trae todo**")
	a.dice(a.dueno, "como registro un cobro", "**Cobrarle a un cliente**")
	if r := preguntar(a.dueno, "como creo un producto", "", ""); r.Muestrame == nil || *r.Muestrame != "Crear un producto" {
		t.Errorf("muéstrame: %+v", r)
	}

	titulos := preguntar(a.dueno, "¿Cómo se hace?", "", "").Sugerencias
	if len(titulos) <= 10 {
		t.Fatalf("pocas guías: %v", titulos)
	}
	for _, titulo := range titulos {
		a.dice(a.dueno, titulo, "**"+titulo+"**")
	}
}

func TestElAsistenteSoloContestaLoQueElRolDejaVer(t *testing.T) {
	a := abrirAsistido(t)
	vendedor := a.c.WithToken(token(t, a.c, usuario(t, a.c, &a.empresa, models.Vendedor)))

	sugerencias := preguntar(vendedor, "", "", "").Sugerencias
	if !slices.Contains(sugerencias, "Ventas de hoy") || slices.Contains(sugerencias, "¿Cuánto hay en caja?") ||
		slices.Contains(sugerencias, "¿Quién me debe?") {
		t.Errorf("sugerencias del vendedor: %v", sugerencias)
	}
	for _, pregunta := range []string{"quien me debe", "a quien le debo", "cuanto hay en caja", "cuanto gane hoy", "compras de hoy"} {
		a.dice(vendedor, pregunta, "Tu usuario no tiene permiso para ver eso.")
	}
	if texto := preguntar(vendedor, "ventas de hoy", "", "").Texto; strings.Contains(texto, "Ganancia") {
		t.Errorf("el vendedor ve la ganancia: %q", texto)
	}
}
