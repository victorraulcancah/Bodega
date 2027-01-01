// Package planes es lo que incluye cada plan de alquiler.
//
// Límites: tope por bodega. Productos y usuarios cuentan lo que hay activo;
// comprobantes SUNAT y consultas de DNI/RUC cuentan por mes calendario.
// Funciones: lo que el plan trae además de vender y cobrar.
//
//	compras -> compras, proveedores y cuentas por pagar
//	credito -> estado de cuenta, anticipos y líneas de crédito
package planes

import (
	"slices"
	"strings"
)

type Plan struct {
	Nombre    string
	Precio    int
	Limites   map[string]int
	Funciones []string
}

// Predeterminado es lo que se asigna a una bodega nueva si no se indica otro.
const Predeterminado = "minimarket"

var planes = map[string]Plan{
	"basico": {
		Nombre: "Básico", Precio: 30,
		Limites:   map[string]int{"usuarios": 2, "productos": 500, "comprobantes_mes": 100, "consultas_mes": 30},
		Funciones: []string{},
	},
	"bodega": {
		Nombre: "Bodega", Precio: 50,
		Limites:   map[string]int{"usuarios": 4, "productos": 2000, "comprobantes_mes": 400, "consultas_mes": 100},
		Funciones: []string{"compras", "credito"},
	},
	"minimarket": {
		Nombre: "Minimarket", Precio: 80,
		Limites:   map[string]int{"usuarios": 8, "productos": 10000, "comprobantes_mes": 1500, "consultas_mes": 400},
		Funciones: []string{"compras", "credito"},
	},
}

// Qué permisos (por módulo) se quitan cuando el plan no trae la función.
var permisosPorFuncion = map[string][]string{
	"compras": {"compras", "proveedores", "cuentas-por-pagar"},
}

// Nombres es cómo se llama cada límite al avisar que se llegó al tope.
var Nombres = map[string]string{
	"usuarios":         "usuarios",
	"productos":        "productos",
	"comprobantes_mes": "comprobantes electrónicos este mes",
	"consultas_mes":    "consultas de DNI y RUC este mes",
}

// Codigo es el plan que rige: el indicado, o el predeterminado si no existe.
func Codigo(codigo string) string {
	if _, ok := planes[codigo]; ok {
		return codigo
	}

	return Predeterminado
}

// Codigos son los planes que se pueden elegir.
var Codigos = []string{"basico", "bodega", "minimarket"}

// De devuelve el plan con ese código, o el predeterminado.
func De(codigo string) Plan {
	if plan, ok := planes[codigo]; ok {
		return plan
	}

	return planes[Predeterminado]
}

func Tiene(codigo, funcion string) bool {
	return slices.Contains(De(codigo).Funciones, funcion)
}

// Filtrar quita los permisos de los módulos que el plan no trae.
func Filtrar(codigo string, permisos []string) []string {
	var quitar []string
	for funcion, modulos := range permisosPorFuncion {
		if !Tiene(codigo, funcion) {
			quitar = append(quitar, modulos...)
		}
	}

	resultado := []string{}
	for _, clave := range permisos {
		modulo, _, _ := strings.Cut(clave, ".")
		if !slices.Contains(quitar, modulo) {
			resultado = append(resultado, clave)
		}
	}

	return resultado
}
