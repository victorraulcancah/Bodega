package facturacion

import (
	"fmt"
	"math"
	"strings"
)

var (
	unidades         = []string{"", "UNO", "DOS", "TRES", "CUATRO", "CINCO", "SEIS", "SIETE", "OCHO", "NUEVE"}
	hastaVeinteNueve = map[int64]string{
		10: "DIEZ", 11: "ONCE", 12: "DOCE", 13: "TRECE", 14: "CATORCE", 15: "QUINCE",
		16: "DIECISÉIS", 17: "DIECISIETE", 18: "DIECIOCHO", 19: "DIECINUEVE", 20: "VEINTE",
		21: "VEINTIUNO", 22: "VEINTIDÓS", 23: "VEINTITRÉS", 24: "VEINTICUATRO", 25: "VEINTICINCO",
		26: "VEINTISÉIS", 27: "VEINTISIETE", 28: "VEINTIOCHO", 29: "VEINTINUEVE",
	}
	decenas  = []string{"", "", "", "TREINTA", "CUARENTA", "CINCUENTA", "SESENTA", "SETENTA", "OCHENTA", "NOVENTA"}
	centenas = []string{"", "CIENTO", "DOSCIENTOS", "TRESCIENTOS", "CUATROCIENTOS", "QUINIENTOS", "SEISCIENTOS", "SETECIENTOS", "OCHOCIENTOS", "NOVECIENTOS"}
)

// EnLetras escribe un importe como va en los comprobantes:
// CIENTO VEINTE CON 50/100 SOLES. Igual que salían antes, sin apócope
// ("VEINTIUNO MIL") y con doble espacio después de CERO.
func EnLetras(monto float64, moneda string) string {
	total := int64(math.Round(monto * 100))
	entero, centavos := total/100, total%100

	letras := "CERO "
	if entero > 0 {
		letras = millares(entero)
	}
	nombre := "SOLES"
	if moneda == "USD" {
		nombre = "DÓLARES"
	}

	return fmt.Sprintf("%s CON %02d/100 %s", letras, centavos, nombre)
}

func millares(n int64) string {
	switch {
	case n < 1000:
		return cientos(n)
	case n < 1_000_000:
		prefijo := "MIL"
		if n/1000 > 1 {
			prefijo = cientos(n/1000) + " MIL"
		}

		return strings.TrimSpace(prefijo + " " + cientos(n%1000))
	default:
		prefijo := "UN MILLÓN"
		if n/1_000_000 > 1 {
			prefijo = millares(n/1_000_000) + " MILLONES"
		}

		return strings.TrimSpace(prefijo + " " + millares(n%1_000_000))
	}
}

func cientos(n int64) string {
	if n == 100 {
		return "CIEN"
	}
	resto := n % 100
	var cola string
	switch {
	case resto == 0:
	case resto < 10:
		cola = unidades[resto]
	case resto < 30:
		cola = hastaVeinteNueve[resto]
	case resto%10 == 0:
		cola = decenas[resto/10]
	default:
		cola = decenas[resto/10] + " Y " + unidades[resto%10]
	}

	return strings.TrimSpace(centenas[n/100] + " " + cola)
}
