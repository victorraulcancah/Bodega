package respuesta

import (
	"fmt"

	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"
)

// Positivo es el "gt:0" de Laravel.
func Positivo(campo string) validation.Rule {
	return rule.Message(rule.Min(0.000001), "El campo "+campo+" debe ser mayor que 0.")
}

// Distintos es el "distinct" de Laravel sobre un campo de una lista: marca cada
// fila que repite un valor.
func Distintos[T comparable](lista, campo string, valores []T) error {
	veces := map[T]int{}
	for _, v := range valores {
		veces[v]++
	}
	var errores validation.Errors
	for i, v := range valores {
		if veces[v] > 1 {
			clave := fmt.Sprintf("%s.%d.%s", lista, i, campo)
			errores.Add(clave, "El campo "+clave+" contiene un valor duplicado.")
		}
	}
	if len(errores) == 0 {
		return nil
	}

	return &web.InputError{Fields: errores}
}
