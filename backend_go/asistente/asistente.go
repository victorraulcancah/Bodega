// Package asistente contesta, sin IA, cómo se hace cada cosa y cómo va la
// bodega. Solo mira: no cambia nada.
package asistente

import (
	"context"
	"math"
	"regexp"
	"slices"
	"strconv"
	"strings"

	"go.laravel.com/date"
	"go.laravel.com/str"

	"app/acceso"
	"app/caja"
	"app/cuentas"
	"app/inquilino"
	"app/inventario"
	"app/models"
	"app/reportes"
	"app/ventas"
)

// Respuesta es lo que se muestra: el texto, qué más preguntar y a dónde ir.
type Respuesta struct {
	Texto       string   `json:"texto"`
	Sugerencias []string `json:"sugerencias"`
	Ir          *string  `json:"ir"`
	Muestrame   *string  `json:"muestrame"`
}

const (
	pideProducto = "¿Qué producto busco? Escribe su nombre."
	pideCliente  = "¿De qué cliente? Escribe su nombre."
)

var puedeVerProductos = []string{"productos.ver", "almacen.ver", "lista-de-precios.ver", "ventas.crear"}

// Lo que se puede preguntar y el permiso que pide (basta uno).
var preguntas = map[string][]string{
	"Ventas de hoy":                {"ventas.ver"},
	"Ventas de este mes":           {"ventas.ver"},
	"Lo más vendido":               {"ventas.ver"},
	"¿Qué compró un cliente?":      {"ventas.ver"},
	"¿Cuánto gané hoy?":            {"ganancias.ver"},
	"¿Cuánto gané este mes?":       {"ganancias.ver"},
	"¿Cuánto hay en caja?":         {"caja.ver"},
	"¿Quién me debe?":              {"cuentas-por-cobrar.ver"},
	"¿A quién le debo?":            {"cuentas-por-pagar.ver"},
	"Deudas vencidas":              {"cuentas-por-pagar.ver"},
	"Compras de hoy":               {"compras.ver"},
	"Compras por recibir":          {"compras.ver"},
	"Productos sin stock":          puedeVerProductos,
	"Precio de un producto":        puedeVerProductos,
	"Boletas pendientes con SUNAT": {"comprobantes.ver"},
}

// Qué se sugiere primero en cada pantalla.
var porPantalla = map[string][]string{
	"ventas":               {"Ventas de hoy", "Lo más vendido", "¿Qué compró un cliente?", "Hacer una venta", "Vender fiado"},
	"compras":              {"Compras de hoy", "Compras por recibir", "Registrar una compra", "Pagar una compra con varios métodos", "Devolverle mercadería al proveedor"},
	"recepcion-de-compras": {"Compras por recibir", "Recibir una compra que llega después", "Si el proveedor no trae todo"},
	"productos":            {"Precio de un producto", "Productos sin stock", "Lo más vendido", "Crear un producto"},
	"almacen":              {"Productos sin stock", "Precio de un producto", "Compras por recibir"},
	"kardex":               {"Precio de un producto", "Productos sin stock"},
	"lista-de-precios":     {"Precio de un producto", "Lo más vendido"},
	"caja":                 {"¿Cuánto hay en caja?", "Ventas de hoy", "Abrir la caja", "Cerrar la caja"},
	"cuentas-por-cobrar":   {"¿Quién me debe?", "¿Qué compró un cliente?", "Cobrarle a un cliente", "Vender fiado"},
	"clientes":             {"¿Quién me debe?", "¿Qué compró un cliente?", "Cobrarle a un cliente"},
	"estado-de-cuenta":     {"¿Quién me debe?", "¿Qué compró un cliente?", "Cobrarle a un cliente"},
	"cuentas-por-pagar":    {"¿A quién le debo?", "Deudas vencidas", "Pagarle a un proveedor"},
	"proveedores":          {"¿A quién le debo?", "Compras por recibir", "Registrar un proveedor"},
	"ganancias":            {"¿Cuánto gané hoy?", "¿Cuánto gané este mes?", "Lo más vendido"},
	"comprobantes":         {"Boletas pendientes con SUNAT", "Ventas de hoy", "Hacer una venta"},
}

var generales = []string{"Ventas de hoy", "¿Cuánto hay en caja?", "¿Quién me debe?", "Productos sin stock"}

// Palabras que no dicen qué buscar: lo que queda es el nombre.
var relleno = strings.Fields(`a al algo ano ayer buscar busca busco cliente clientes cobrar como compra compras compro
	cual cuales cuanto cuanta cuantos cuantas cuesta cuestan da dame datos de debe deben del deuda deudas dime el en es
	esta este fiado hay hoy la las le llevo lo los me mes mi muestrame numero pasada pasado por precio precios producto
	productos que queda quedan quien quiero saber se semana stock su sus telefono tengo tiene un una vale valen ver y`)

var (
	noLetras   = regexp.MustCompile(`[^a-z0-9 ]+`)
	palabras   = regexp.MustCompile(`[a-z]+`)
	esSaludo   = regexp.MustCompile(`^(hola|holi|buenas|buenos dias|buenas tardes|buenas noches|hey|que tal)\b`)
	esGracias  = regexp.MustCompile(`^(muchas )?(gracias|genial|perfecto|ok|listo)\b`)
	conComo    = regexp.MustCompile(`\b(como|pasos|ensename|explicame)\b`)
	conAccion  = regexp.MustCompile(`^(crear|abrir|cerrar|registrar|hacer|cobrarle|pagarle|agregar|devolver|recibir|vender)\b`)
	porPagar   = regexp.MustCompile(`\b(debo|debemos|por pagar)\b`)
	porCobrar  = regexp.MustCompile(`\b(debe|deben|deuda|deudas|por cobrar|fiados?|morosos)\b`)
	queCompro  = regexp.MustCompile(`\b(que compro|que llevo|compras de)\b`)
	deCaja     = regexp.MustCompile(`\b(caja|efectivo)\b`)
	deCompras  = regexp.MustCompile(`\b(compras?|compre|comprado|gaste)\b`)
	deVentas   = regexp.MustCompile(`\b(ventas?|vendi|vendimos|vendido)\b`)
	conPeriodo = regexp.MustCompile(`\b(hoy|ayer|semana|mes)\b`)
	conMes     = regexp.MustCompile(`\bmes\b`)
)

// «¿Cuánto debe Rosa?» → «cuanto debe rosa».
func normalizar(texto string) string {
	return str.Squish(noLetras.ReplaceAllString(str.ASCII(strings.ToLower(texto)), " "))
}

func hay(q string, frases ...string) bool {
	return slices.ContainsFunc(frases, func(f string) bool { return strings.Contains(q, f) })
}

func soles(monto float64) string { return "S/ " + inventario.Soles(monto) }

func unidades(n float64) string {
	texto := inventario.Soles(n) // con comas de millar
	entero, _, _ := strings.Cut(texto, ".")
	if n == math.Floor(n) {
		return entero
	}
	_, decimales, _ := strings.Cut(strconv.FormatFloat(n, 'f', 3, 64), ".")

	return entero + "." + strings.TrimRight(decimales, "0")
}

func plural(n int, uno, varios string) string {
	if n == 1 {
		return uno
	}

	return varios
}

func coincide(buscado, nombre string) bool {
	donde := normalizar(nombre)

	return !slices.ContainsFunc(strings.Fields(buscado), func(p string) bool { return !strings.Contains(donde, p) })
}

// Lo que queda de la pregunta sin el relleno: el nombre a buscar.
func termino(q string) string {
	return strings.Join(slices.DeleteFunc(strings.Fields(q), func(p string) bool { return slices.Contains(relleno, p) }), " ")
}

func decir(texto string, ir string, sugerencias ...string) Respuesta {
	r := Respuesta{Texto: texto, Sugerencias: sugerencias}
	if r.Sugerencias == nil {
		r.Sugerencias = []string{}
	}
	if ir != "" {
		r.Ir = &ir
	}

	return r
}

func lineas(texto []string) string { return strings.Join(texto, "\n") }

// Una conversación guarda quién pregunta y lo que puede ver.
type charla struct {
	ctx      context.Context
	usuario  *models.User
	permisos []string
}

func (c *charla) puede(alguno ...string) bool {
	return slices.ContainsFunc(alguno, func(p string) bool { return slices.Contains(c.permisos, p) })
}

func (c *charla) guias() []Guia {
	var suyas []Guia
	for _, g := range guias {
		if c.puede(g.Permiso) {
			suyas = append(suyas, g)
		}
	}

	return suyas
}

func titulos(lista []Guia) []string {
	var t []string
	for _, g := range lista {
		t = append(t, g.Titulo)
	}

	return t
}

// Responder contesta una pregunta. Anterior es lo último que dijo el asistente y
// pantalla dónde está quien pregunta.
func Responder(ctx context.Context, usuario *models.User, pregunta, anterior, pantalla string) (Respuesta, error) {
	permisos, err := acceso.Permisos(ctx, usuario)
	if err != nil {
		return Respuesta{}, err
	}
	c := &charla{ctx, usuario, permisos}
	q := normalizar(pregunta)

	if q == "" {
		return c.saludo(pantalla), nil
	}
	for _, g := range c.guias() {
		if normalizar(g.Titulo) == q {
			return explicar(g), nil
		}
	}

	corta := len(palabras.FindAllString(q, -1)) <= 4
	switch {
	case corta && esSaludo.MatchString(q):
		return c.saludo(pantalla), nil
	case corta && esGracias.MatchString(q):
		return decir("¡De nada! Si necesitas algo más, aquí estoy.", ""), nil
	case hay(q, "que puedes hacer", "que sabes", "que haces", "para que sirves", "ayuda"):
		return c.capacidades(), nil
	case slices.Contains([]string{"como se hace", "guias", "manuales", "tutoriales"}, q):
		return c.listaDeGuias(), nil
	}

	guia := c.guiaPara(q)
	if guia != nil && (conComo.MatchString(q) || conAccion.MatchString(q)) {
		return explicar(*guia), nil
	}
	if r, err := c.datos(q); err != nil || r != nil {
		if err != nil {
			return Respuesta{}, err
		}

		return *r, nil
	}

	// La respuesta a algo que se acaba de preguntar: el nombre que faltaba.
	switch anterior {
	case pideProducto:
		return c.productos(q)
	case pideCliente:
		return c.comprasDeCliente(q, "")
	}
	if guia != nil {
		return explicar(*guia), nil
	}

	// Un par de palabras sueltas: quizá es el nombre de un producto.
	if len(palabras.FindAllString(q, -1)) <= 3 && c.puede(puedeVerProductos...) {
		hallados, err := c.buscarProductos(q)
		if err != nil {
			return Respuesta{}, err
		}
		if len(hallados) > 0 {
			return fichas(hallados), nil
		}
	}

	return decir("No te entendí. Prueba con una de estas, o escribe por ejemplo **precio del arroz**.", "", c.sugerencias(pantalla)...), nil
}

// Las preguntas sobre los datos de la bodega; nil si no es ninguna.
func (c *charla) datos(q string) (*Respuesta, error) {
	var r Respuesta
	var err error
	switch {
	case hay(q, "alerta", "avisos", "que hay pendiente"):
		r, err = c.alertas()
	case hay(q, "sunat", "boletas pendientes", "facturas pendientes"):
		r, err = c.sunat()
	case hay(q, "por recibir", "por llegar", "falta llegar", "no ha llegado"):
		r, err = c.porRecibir()
	case hay(q, "sin stock", "agotad", "se acab", "no tengo stock"):
		r, err = c.sinStock()
	case hay(q, "mas vendido", "se vende mas", "vendo mas"):
		r, err = c.masVendidos(q)
	case hay(q, "ganancia", "gane", "ganado", "ganando", "utilidad"):
		r, err = c.ganancias(q)
	case hay(q, "vencid"):
		r, err = c.vencidas()
	case porPagar.MatchString(q):
		r, err = c.pendientes(models.AbonoPago, "")
	case porCobrar.MatchString(q):
		r, err = c.pendientes(models.AbonoCobro, termino(q))
	case queCompro.MatchString(q) && !hay(q, "compras de hoy", "compras de ayer", "compras de este", "compras de esta", "compras de la", "compras del"):
		r, err = c.comprasDeCliente(termino(q), q)
	case deCaja.MatchString(q):
		r, err = c.caja()
	case deCompras.MatchString(q):
		r, err = c.compras(q)
	case deVentas.MatchString(q):
		r, err = c.ventas(q)
	case hay(q, "precio", "stock", "cuanto hay", "cuanto queda", "producto", "cuesta", "cuanto esta"):
		r, err = c.productos(termino(q))
	default:
		return nil, nil
	}

	return &r, err
}

func (c *charla) saludo(pantalla string) Respuesta {
	nombre, _, _ := strings.Cut(c.usuario.Name, " ")

	return decir("¡Hola, "+nombre+"! Te explico cómo se hace cada cosa y te digo cómo va tu bodega. Toca una pregunta o escríbeme.",
		"", c.sugerencias(pantalla)...)
}

func (c *charla) capacidades() Respuesta {
	texto := []string{"Esto me puedes preguntar. Solo miro, no cambio nada:"}
	for _, e := range [][2]string{
		{"ventas.ver", "**Ventas**: «ventas de hoy», «ventas del mes pasado», «lo más vendido», «qué compró Rosa»."},
		{"ganancias.ver", "**Ganancias**: «cuánto gané esta semana»."},
		{"caja.ver", "**Caja**: «cuánto hay en caja»."},
		{"cuentas-por-cobrar.ver", "**Fiados**: «quién me debe», «cuánto me debe Rosa»."},
		{"cuentas-por-pagar.ver", "**Lo que debes**: «a quién le debo», «deudas vencidas»."},
		{"compras.ver", "**Compras**: «compras de hoy», «compras por recibir»."},
		{"productos.ver", "**Productos**: «precio del arroz», «productos sin stock»."},
		{"comprobantes.ver", "**SUNAT**: «boletas pendientes»."},
	} {
		if c.puede(e[0]) {
			texto = append(texto, "- "+e[1])
		}
	}
	if len(c.guias()) > 0 {
		texto = append(texto, "- **Cómo se hace**: «cómo abro la caja», «cómo registro una compra».")
	}

	return decir(lineas(texto), "", c.sugerencias("")...)
}

func (c *charla) listaDeGuias() Respuesta {
	lista := titulos(c.guias())
	if len(lista) == 0 {
		return decir("Todavía no hay guías para lo que hace tu usuario.", "")
	}

	return decir("¿Qué quieres aprender a hacer?", "", lista...)
}

// Lo que se le sugiere preguntar, según la pantalla y lo que puede ver.
func (c *charla) sugerencias(pantalla string) []string {
	deGuias := titulos(c.guias())
	posibles, ok := porPantalla[pantalla]
	if !ok {
		posibles = generales
	}

	lista := []string{}
	for _, s := range posibles {
		permisos, es := preguntas[s]
		if (es && c.puede(permisos...)) || (!es && slices.Contains(deGuias, s)) {
			lista = append(lista, s)
		}
	}
	for _, permisos := range preguntas {
		if c.puede(permisos...) {
			lista = append(lista, "Alertas del negocio")

			break
		}
	}
	if len(deGuias) > 0 {
		lista = append(lista, "¿Cómo se hace?")
	}

	return append(lista, "¿Qué puedes hacer?")
}

// La guía que mejor calza; una frase dice más que una palabra suelta.
func (c *charla) guiaPara(q string) *Guia {
	var mejor *Guia
	puntos := 0
	for _, g := range c.guias() {
		p := 0
		for _, clave := range g.Claves {
			if strings.HasPrefix(q, clave) || strings.Contains(q, " "+clave) {
				n := 1 + strings.Count(clave, " ")
				p += n * n
			}
		}
		if p > puntos {
			mejor, puntos = &g, p
		}
	}

	return mejor
}

func explicar(g Guia) Respuesta {
	texto := []string{"**" + g.Titulo + "**"}
	for i, paso := range g.Pasos {
		texto = append(texto, strconv.Itoa(i+1)+". "+paso)
	}
	r := decir(lineas(append(texto, g.Final)), g.Modulo, "¿Cómo se hace?")
	if g.Muestrame != "" {
		r.Muestrame = &g.Muestrame
	}

	return r
}

func sinPermiso() Respuesta {
	return decir("Tu usuario no tiene permiso para ver eso. Pídeselo al dueño de la bodega.", "")
}

// Desde, hasta y cómo se dice.
func (c *charla) periodo(q, porDefecto string) (string, string, string) {
	hoy := date.Today(c.ctx)
	clave := porDefecto
	switch {
	case strings.Contains(q, "ayer"):
		clave = "ayer"
	case strings.Contains(q, "semana pasada"):
		clave = "semana pasada"
	case strings.Contains(q, "semana"):
		clave = "semana"
	case strings.Contains(q, "mes pasado"):
		clave = "mes pasado"
	case conMes.MatchString(q):
		clave = "mes"
	case strings.Contains(q, "hoy"):
		clave = "hoy"
	}

	// La semana empieza el lunes.
	lunes := hoy.AddDays(-((int(hoy.Weekday()) + 6) % 7))
	primero := hoy.String()[:8] + "01"
	switch clave {
	case "ayer":
		ayer := hoy.AddDays(-1).String()

		return ayer, ayer, "ayer"
	case "semana":
		return lunes.String(), hoy.String(), "esta semana"
	case "semana pasada":
		return lunes.AddDays(-7).String(), lunes.AddDays(-1).String(), "la semana pasada"
	case "mes":
		return primero, hoy.String(), "este mes"
	case "mes pasado":
		dia, _ := strconv.Atoi(hoy.String()[8:])
		ultimo := hoy.AddDays(-dia).String()

		return ultimo[:8] + "01", ultimo, "el mes pasado"
	}

	return hoy.String(), hoy.String(), "hoy"
}

func (c *charla) ventas(q string) (Respuesta, error) {
	if !c.puede("ventas.ver") {
		return sinPermiso(), nil
	}
	desde, hasta, cuando := c.periodo(q, "hoy")
	r, err := reportes.Ventas(c.ctx, desde, hasta)
	if err != nil {
		return Respuesta{}, err
	}
	if r.Cantidad == 0 {
		return decir("No hay ventas "+cuando+".", "ventas", "Ventas de este mes"), nil
	}

	texto := []string{"Vendiste **" + soles(r.Total) + "** " + cuando + ", en " + strconv.FormatInt(r.Cantidad, 10) + " " +
		plural(int(r.Cantidad), "venta", "ventas") + "."}
	if c.puede("ganancias.ver") {
		texto = append(texto, "Ganancia: **"+soles(r.Ganancia)+"**")
	}
	top, err := reportes.VentasPorProducto(c.ctx, desde, hasta, "importe", 3)
	if len(top) > 0 {
		texto = append(texto, "Lo que más salió:")
		for _, p := range top {
			texto = append(texto, "- "+p.Producto+": "+soles(p.Importe))
		}
	}

	return decir(lineas(texto), "ventas", "Ventas de este mes", "Lo más vendido"), err
}

func (c *charla) masVendidos(q string) (Respuesta, error) {
	if !c.puede("ventas.ver") {
		return sinPermiso(), nil
	}
	desde, hasta, cuando := c.periodo(q, "mes")
	filas, err := reportes.VentasPorProducto(c.ctx, desde, hasta, "importe", 8)
	if err != nil || len(filas) == 0 {
		return decir("No hay ventas "+cuando+".", "ventas"), err
	}
	texto := []string{"Lo más vendido " + cuando + ":"}
	for i, p := range filas {
		texto = append(texto, strconv.Itoa(i+1)+". "+p.Producto+": **"+soles(p.Importe)+"**")
	}

	return decir(lineas(texto), "ventas", "Productos sin stock"), nil
}

func (c *charla) ganancias(q string) (Respuesta, error) {
	if !c.puede("ganancias.ver") {
		return sinPermiso(), nil
	}
	desde, hasta, cuando := c.periodo(q, "hoy")
	r, err := reportes.Ventas(c.ctx, desde, hasta)
	if err != nil {
		return Respuesta{}, err
	}
	if r.Cantidad == 0 {
		return decir("No hay ventas "+cuando+", así que todavía no hay ganancia.", "ganancias", "¿Cuánto gané este mes?"), nil
	}
	texto := []string{"Ganaste **" + soles(r.Ganancia) + "** " + cuando + ", de " + soles(r.Total) + " vendidos."}
	filas, err := reportes.VentasPorProducto(c.ctx, desde, hasta, "ganancia", 5)
	if len(filas) > 0 {
		texto = append(texto, "Lo que más te dejó:")
		for _, p := range filas {
			texto = append(texto, "- "+p.Producto+": "+soles(p.Ganancia))
		}
	}

	return decir(lineas(texto), "ganancias", "¿Cuánto gané este mes?", "Lo más vendido"), err
}

func nombreDe(p *models.Contacto) string {
	if p == nil {
		return "Sin proveedor"
	}

	return p.Nombre
}

func (c *charla) compras(q string) (Respuesta, error) {
	if !c.puede("compras.ver") {
		return sinPermiso(), nil
	}
	desde, hasta, cuando := c.periodo(q, "hoy")
	compras, err := inquilino.Consulta[models.Compra](c.ctx).With("proveedor").WhereNull("anulada_el").
		Where("fecha", ">=", desde+" 00:00:00").Where("fecha", "<=", hasta+" 23:59:59").OrderByDesc("id").Get(c.ctx)
	if err != nil || len(compras) == 0 {
		return decir("No registraste compras "+cuando+".", "compras", "Compras por recibir"), err
	}
	total := 0.0
	for _, compra := range compras {
		total += compra.Total
	}
	n := len(compras)
	texto := []string{"Compraste **" + soles(total) + "** " + cuando + ", en " + strconv.Itoa(n) + " " + plural(n, "compra", "compras") + "."}
	for _, compra := range compras[:min(n, 8)] {
		texto = append(texto, "- "+nombreDe(compra.Proveedor)+": "+soles(compra.Total))
	}

	return decir(lineas(texto), "compras", "Compras por recibir", "¿A quién le debo?"), nil
}

func (c *charla) comprasPorRecibir() ([]models.Compra, error) {
	compras, err := inquilino.Consulta[models.Compra](c.ctx).With("proveedor").WhereNull("anulada_el").
		WhereNull("recibida_el").WhereNotNull("por_recibir").OrderBy("id").Get(c.ctx)

	return slices.DeleteFunc(compras, func(compra models.Compra) bool {
		return compra.PorRecibir == nil ||
			!slices.ContainsFunc(compra.PorRecibir.V, func(l models.PorLlegar) bool { return l.Cantidad > 0 })
	}), err
}

func (c *charla) porRecibir() (Respuesta, error) {
	if !c.puede("compras.ver") {
		return sinPermiso(), nil
	}
	compras, err := c.comprasPorRecibir()
	if err != nil || len(compras) == 0 {
		return decir("No tienes compras pendientes de recibir.", "recepcion-de-compras", "Compras de hoy"), err
	}
	n := len(compras)
	texto := []string{"Tienes **" + strconv.Itoa(n) + "** " + plural(n, "compra", "compras") + " por recibir:"}
	for _, compra := range compras[:min(n, 10)] {
		texto = append(texto, "- "+nombreDe(compra.Proveedor)+", del "+compra.Fecha.Format("02/01")+": "+soles(compra.Total))
	}

	return decir(lineas(texto), "recepcion-de-compras", "Recibir una compra que llega después", "Si el proveedor no trae todo"), nil
}

func (c *charla) caja() (Respuesta, error) {
	if !c.puede("caja.ver") {
		return sinPermiso(), nil
	}
	estado, err := caja.Actual(c.ctx, c.usuario)
	if err != nil || estado == nil {
		return decir("La caja está **cerrada**.", "caja", "Abrir la caja", "Ventas de hoy"), err
	}

	return decir("La caja está abierta. Deberías tener **"+soles(estado.Esperado)+"** en efectivo.", "caja",
		"Ventas de hoy", "Cerrar la caja"), nil
}

func (c *charla) pendientes(tipo, nombre string) (Respuesta, error) {
	cobro := tipo == models.AbonoCobro
	modulo := "cuentas-por-pagar"
	if cobro {
		modulo = "cuentas-por-cobrar"
	}
	if !c.puede(modulo + ".ver") {
		return sinPermiso(), nil
	}
	resumen, err := cuentas.Pendientes(c.ctx, tipo)
	if err != nil {
		return Respuesta{}, err
	}
	personas := resumen.Cuentas
	if nombre != "" {
		personas = slices.DeleteFunc(personas, func(p cuentas.Cuenta) bool { return !coincide(nombre, p.Contacto.Nombre) })
		if len(personas) == 0 {
			return decir("No encontré ningún fiado pendiente a nombre de «"+nombre+"».", modulo, "¿Quién me debe?"), nil
		}
	}
	if len(personas) == 0 {
		if cobro {
			return decir("Nadie te debe nada. 👍", modulo), nil
		}

		return decir("No le debes nada a nadie. 👍", modulo), nil
	}

	total := 0.0
	for _, p := range personas {
		total += p.Saldo
	}
	encabezado, siguientes := "Debes **", []string{"Deudas vencidas", "Pagarle a un proveedor"}
	if cobro {
		encabezado, siguientes = "Te deben **", []string{"Cobrarle a un cliente", "¿Qué compró un cliente?"}
	}
	texto := []string{encabezado + soles(total) + "**:"}
	for _, p := range personas[:min(len(personas), 10)] {
		texto = append(texto, "- "+p.Contacto.Nombre+": "+soles(p.Saldo))
	}
	if len(personas) > 10 {
		texto = append(texto, "Y "+strconv.Itoa(len(personas)-10)+" más.")
	}

	return decir(lineas(texto), modulo, siguientes...), nil
}

func saldoDe(d models.Deuda) float64 { return inventario.Redondear(d.Monto-d.Pagado(), 2) }

func (c *charla) deudasVencidas() ([]models.Deuda, error) {
	deudas, err := inquilino.Consulta[models.Deuda](c.ctx).With("proveedor", "abonos").WhereNull("anulada_el").
		WhereNotNull("vence").Where("vence", "<", date.Today(c.ctx).String()).OrderBy("vence").Get(c.ctx)

	return slices.DeleteFunc(deudas, func(d models.Deuda) bool { return saldoDe(d) <= 0.001 }), err
}

func (c *charla) vencidas() (Respuesta, error) {
	if !c.puede("cuentas-por-pagar.ver") {
		return sinPermiso(), nil
	}
	deudas, err := c.deudasVencidas()
	if err != nil || len(deudas) == 0 {
		return decir("No tienes ninguna deuda vencida con proveedores. 👍", "cuentas-por-pagar", "¿A quién le debo?"), err
	}
	n := len(deudas)
	texto := []string{"Se te pasó la fecha de pago de **" + strconv.Itoa(n) + "** " + plural(n, "deuda", "deudas") + ":"}
	for _, d := range deudas[:min(n, 10)] {
		quien := d.Concepto
		if d.Proveedor != nil {
			quien = d.Proveedor.Nombre
		}
		texto = append(texto, "- "+quien+": "+soles(saldoDe(d))+", venció el "+d.Vence.Format("02/01"))
	}

	return decir(lineas(texto), "cuentas-por-pagar", "Pagarle a un proveedor"), nil
}

func (c *charla) agotados() (int, error) {
	n, err := inquilino.Consulta[models.Producto](c.ctx).WhereEq("activo", true).Where("stock", "<=", 0).Count(c.ctx)

	return n, err
}

func (c *charla) sinStock() (Respuesta, error) {
	if !c.puede(puedeVerProductos...) {
		return sinPermiso(), nil
	}
	total, err := c.agotados()
	if err != nil || total == 0 {
		return decir("Todos tus productos tienen stock. 👍", "productos"), err
	}
	primeros, err := inquilino.Consulta[models.Producto](c.ctx).WhereEq("activo", true).Where("stock", "<=", 0).
		OrderBy("nombre").Limit(12).Get(c.ctx)
	texto := []string{"Tienes **" + strconv.Itoa(total) + "** " + plural(total, "producto", "productos") + " sin stock:"}
	for _, p := range primeros {
		texto = append(texto, "- "+p.Nombre)
	}
	if total > 12 {
		texto = append(texto, "Y "+strconv.Itoa(total-12)+" más.")
	}

	return decir(lineas(texto), "productos", "Registrar una compra", "Compras por recibir"), err
}

func (c *charla) productos(buscado string) (Respuesta, error) {
	if !c.puede(puedeVerProductos...) {
		return sinPermiso(), nil
	}
	if len([]rune(buscado)) < 2 {
		return decir(pideProducto, ""), nil
	}
	hallados, err := c.buscarProductos(buscado)
	if err != nil || len(hallados) == 0 {
		return decir("No encontré ningún producto con «"+buscado+"». Prueba con otra palabra.", "productos"), err
	}

	return fichas(hallados), nil
}

// Se compara sin tildes: "azucar" encuentra "Azúcar".
func (c *charla) buscarProductos(buscado string) ([]models.Producto, error) {
	todos, err := inquilino.Consulta[models.Producto](c.ctx).Select("id", "nombre").WhereEq("activo", true).
		OrderBy("nombre").Get[models.Producto](c.ctx)
	if err != nil {
		return nil, err
	}
	var ids []int64
	for _, p := range todos {
		if len(ids) < 5 && coincide(buscado, p.Nombre) {
			ids = append(ids, p.ID)
		}
	}
	if len(ids) == 0 {
		return nil, nil
	}

	return inquilino.Consulta[models.Producto](c.ctx).With("presentaciones").WhereIn("id", ids).OrderBy("nombre").Get(c.ctx)
}

func fichas(productos []models.Producto) Respuesta {
	var texto []string
	for _, p := range productos {
		texto = append(texto, "**"+p.Nombre+"**", "- Hay: "+unidades(p.Stock)+" "+models.MedidaDe(p.UnidadBase).Simbolo)
		for _, x := range p.Presentaciones {
			if x.SeVende && x.PrecioVenta > 0 {
				texto = append(texto, "- "+x.Nombre+": "+soles(x.PrecioVenta))
			}
		}
	}

	return decir(lineas(texto), "productos", "Precio de un producto", "Productos sin stock")
}

func (c *charla) comprasDeCliente(nombre, q string) (Respuesta, error) {
	if !c.puede("ventas.ver") {
		return sinPermiso(), nil
	}
	if len([]rune(nombre)) < 2 {
		return decir(pideCliente, ""), nil
	}
	todos, err := inquilino.Consulta[models.Contacto](c.ctx).WhereEq("tipo", models.Cliente).OrderBy("nombre").Get(c.ctx)
	if err != nil {
		return Respuesta{}, err
	}
	clientes := slices.DeleteFunc(todos, func(x models.Contacto) bool { return !coincide(nombre, x.Nombre) })
	switch {
	case len(clientes) == 0:
		return decir("No encontré ningún cliente con «"+nombre+"».", "clientes", "¿Qué compró un cliente?"), nil
	case len(clientes) > 1:
		var opciones []string
		for _, x := range clientes[:min(len(clientes), 6)] {
			opciones = append(opciones, "Qué compró "+x.Nombre)
		}

		return decir("Hay varios. ¿Cuál es?", "", opciones...), nil
	}

	cliente := clientes[0]
	consulta := inquilino.Consulta[models.Venta](c.ctx).With("lineas.producto").
		WhereEq("cliente_id", cliente.ID).WhereNull("anulada_el")
	cuando := ""
	if conPeriodo.MatchString(q) {
		var desde, hasta string
		desde, hasta, cuando = c.periodo(q, "hoy")
		consulta = consulta.Where("fecha", ">=", desde+" 00:00:00").Where("fecha", "<=", hasta+" 23:59:59")
	}
	suyas, err := consulta.OrderByDesc("id").Limit(5).Get(c.ctx)
	if err != nil {
		return Respuesta{}, err
	}
	if len(suyas) == 0 {
		if cuando == "" {
			return decir(cliente.Nombre+" todavía no tiene compras.", "ventas"), nil
		}

		return decir(cliente.Nombre+" no compró nada "+cuando+".", "ventas"), nil
	}

	encabezado := "Lo último que compró **" + cliente.Nombre + "**:"
	if cuando != "" {
		encabezado = "Lo que compró **" + cliente.Nombre + "** " + cuando + ":"
	}
	texto := []string{encabezado}
	for _, v := range suyas {
		texto = append(texto, "**"+v.Fecha.Format("02/01")+"** · "+soles(v.Total)+" · "+v.MedioPagoNombre)
		for _, l := range v.Lineas {
			producto := "Producto"
			if l.Producto != nil {
				producto = l.Producto.Nombre
			}
			texto = append(texto, "- "+producto)
		}
	}

	return decir(lineas(texto), "ventas", "¿Quién me debe?"), nil
}

// Los comprobantes que SUNAT todavía no aceptó.
func (c *charla) sinAceptar() ([]models.Comprobante, error) {
	return inquilino.Consulta[models.Comprobante](c.ctx).Select("id", "empresa_id", "serie", "numero", "total", "estado").
		WhereIn("estado", []string{"pendiente", "error", "rechazado"}).OrderByDesc("id").Get[models.Comprobante](c.ctx)
}

func (c *charla) sunat() (Respuesta, error) {
	if !c.puede("comprobantes.ver") {
		return sinPermiso(), nil
	}
	pendientes, err := c.sinAceptar()
	if err != nil || len(pendientes) == 0 {
		return decir("Todo al día con SUNAT. 👍", "comprobantes"), err
	}
	n := len(pendientes)
	texto := []string{"Hay **" + strconv.Itoa(n) + "** sin aceptar por SUNAT:"}
	for _, x := range pendientes[:min(n, 10)] {
		texto = append(texto, "- "+ventas.NumeroComprobante(x)+": "+soles(x.Total)+" ("+x.Estado+")")
	}

	return decir(lineas(texto), "comprobantes"), nil
}

func (c *charla) alertas() (Respuesta, error) {
	var avisos []string
	avisar := func(n int, uno, varios string) {
		if n > 0 {
			avisos = append(avisos, "- **"+strconv.Itoa(n)+"** "+plural(n, uno, varios)+".")
		}
	}

	if c.puede("caja.ver") {
		estado, err := caja.Actual(c.ctx, c.usuario)
		if err != nil {
			return Respuesta{}, err
		}
		if estado == nil {
			avisos = append(avisos, "- La caja está cerrada.")
		}
	}
	if c.puede(puedeVerProductos...) {
		n, err := c.agotados()
		if err != nil {
			return Respuesta{}, err
		}
		avisar(n, "producto sin stock", "productos sin stock")
	}
	if c.puede("compras.ver") {
		compras, err := c.comprasPorRecibir()
		if err != nil {
			return Respuesta{}, err
		}
		avisar(len(compras), "compra por recibir", "compras por recibir")
	}
	if c.puede("cuentas-por-cobrar.ver") {
		resumen, err := cuentas.Pendientes(c.ctx, models.AbonoCobro)
		if err != nil {
			return Respuesta{}, err
		}
		if resumen.Total > 0 {
			avisos = append(avisos, "- Te deben **"+soles(resumen.Total)+"** de fiados.")
		}
	}
	if c.puede("cuentas-por-pagar.ver") {
		deudas, err := c.deudasVencidas()
		if err != nil {
			return Respuesta{}, err
		}
		avisar(len(deudas), "deuda vencida con proveedores", "deudas vencidas con proveedores")
	}
	if c.puede("comprobantes.ver") {
		pendientes, err := c.sinAceptar()
		if err != nil {
			return Respuesta{}, err
		}
		avisar(len(pendientes), "comprobante sin aceptar por SUNAT", "comprobantes sin aceptar por SUNAT")
	}

	if len(avisos) == 0 {
		return decir("No hay nada pendiente: todo en orden. 👍", ""), nil
	}

	return decir("Esto tienes pendiente:\n"+lineas(avisos), "", "Productos sin stock", "Compras por recibir", "¿Quién me debe?"), nil
}
