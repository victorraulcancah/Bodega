package respuesta

import (
	"errors"

	"go.laravel.com/web"
)

// Filtros lee los de la dirección (?buscar=...). Si falta uno obligatorio
// responde 422, como Laravel; un opcional que no vale se ignora.
func Filtros[T any](r *web.Request) (T, error) {
	filtro, err := r.Query[T]()
	var invalido *web.InputError
	if errors.As(err, &invalido) {
		return filtro, &web.InputError{Fields: invalido.Fields}
	}

	return filtro, err
}
