// Package permisos es todo lo que un rol puede ver o hacer. La clave de cada
// permiso es "modulo.accion" y los módulos coinciden con los de la app. El
// dueño de la bodega tiene siempre todos.
package permisos

import (
	"slices"
	"strings"
)

type Accion struct {
	Clave  string `json:"clave"`
	Nombre string `json:"nombre"`
}

type Modulo struct {
	Modulo   string   `json:"modulo"`
	Nombre   string   `json:"nombre"`
	Acciones []Accion `json:"acciones"`
}

func modulo(clave, nombre string, acciones ...string) Modulo {
	m := Modulo{Modulo: clave, Nombre: nombre}
	for i := 0; i < len(acciones); i += 2 {
		m.Acciones = append(m.Acciones, Accion{Clave: clave + "." + acciones[i], Nombre: acciones[i+1]})
	}

	return m
}

var catalogo = []Modulo{
	modulo("dashboard", "Dashboard", "ver", "Ver el resumen"),
	modulo("ventas", "Ventas",
		"ver", "Ver las ventas",
		"crear", "Vender y cobrar",
		"rebajar", "Cambiar precios al vender",
		"editar", "Corregir ventas ya cobradas",
		"descontar", "Dar descuentos y regalos",
		"anular", "Anular ventas"),
	modulo("compras", "Compras", "ver", "Ver las compras", "crear", "Registrar compras", "anular", "Anular compras"),
	modulo("almacen", "Almacén", "ver", "Ver el almacén", "ajustar", "Ajustar el stock"),
	modulo("kardex", "Kardex", "ver", "Ver los movimientos de cada producto"),
	modulo("lista-de-precios", "Lista de precios", "ver", "Ver los precios", "editar", "Cambiar precios"),
	modulo("caja", "Caja", "ver", "Ver la caja", "abrir", "Abrir y cerrar la caja", "movimientos", "Registrar ingresos y egresos"),
	modulo("metodos-de-pago", "Métodos de pago", "ver", "Ver los métodos de pago", "crear", "Crear y cambiar métodos de pago"),
	modulo("cuentas-por-cobrar", "Cuentas por cobrar",
		"ver", "Ver lo que deben", "cobrar", "Registrar cobros y anticipos", "credito", "Dar líneas de crédito"),
	modulo("cuentas-por-pagar", "Cuentas por pagar", "ver", "Ver lo que se debe", "pagar", "Registrar deudas y pagos"),
	modulo("ganancias", "Ganancias", "ver", "Ver costos y ganancias"),
	modulo("clientes", "Clientes", "ver", "Ver clientes", "crear", "Crear, cambiar y borrar clientes"),
	modulo("proveedores", "Proveedores", "ver", "Ver proveedores", "crear", "Crear, cambiar y borrar proveedores"),
	modulo("productos", "Productos",
		"ver", "Ver productos", "crear", "Crear productos y asignar códigos", "editar", "Cambiar y eliminar productos"),
	modulo("comprobantes", "Boletas y facturas", "ver", "Ver comprobantes", "emitir", "Emitir boletas, facturas y notas"),
}

// SinRol es lo que puede un empleado al que todavía no se le asignó un rol.
func SinRol() []string {
	return []string{"dashboard.ver", "ventas.ver", "ventas.crear", "productos.ver", "comprobantes.ver", "comprobantes.emitir"}
}

// Catalogo son los módulos con sus acciones, para la pantalla de roles.
func Catalogo() []Modulo { return catalogo }

func Todos() []string {
	var claves []string
	for _, m := range catalogo {
		for _, accion := range m.Acciones {
			claves = append(claves, accion.Clave)
		}
	}

	return claves
}

// Completar deja solo claves que existen y agrega "ver" a todo módulo en el
// que se puede hacer algo: no sirve poder vender sin ver las ventas.
func Completar(elegidos []string) []string {
	quiere := slices.Clone(elegidos)
	for _, clave := range elegidos {
		nombre, _, _ := strings.Cut(clave, ".")
		if slices.Contains(Todos(), clave) {
			quiere = append(quiere, nombre+".ver")
		}
	}

	resultado := []string{}
	for _, clave := range Todos() {
		if slices.Contains(quiere, clave) {
			resultado = append(resultado, clave)
		}
	}

	return resultado
}
