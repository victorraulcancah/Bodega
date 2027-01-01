// Package falla son los errores que la API responde a propósito.
package falla

import (
	"errors"
	"net/http"

	"go.laravel.com/validation"
	"go.laravel.com/web"
)

// Falla responde {"message": ...} y, si tiene, "codigo": un identificador
// estable para que las apps reaccionen.
type Falla struct {
	Estado  int
	Mensaje string
	Codigo  string
}

func (f *Falla) Error() string   { return f.Mensaje }
func (f *Falla) StatusCode() int { return f.Estado }

func (f *Falla) Respond(*web.Request) *web.Response {
	cuerpo := map[string]string{"message": f.Mensaje}
	if f.Codigo != "" {
		cuerpo["codigo"] = f.Codigo
	}

	return web.JSON(cuerpo).WithStatus(f.Estado)
}

// Campo es un error de validación sobre un dato, como los de un formulario.
func Campo(campo, mensaje string) error {
	var errores validation.Errors
	errores.Add(campo, mensaje)

	return &web.InputError{Fields: errores}
}

// Es dice si el error ya trae su propia respuesta.
func Es(err error) bool {
	_, ok := errors.AsType[*Falla](err)

	return ok
}

// Denegado es un 403 con código.
func Denegado(codigo, mensaje string) *Falla {
	return &Falla{Estado: http.StatusForbidden, Codigo: codigo, Mensaje: mensaje}
}

// SinPermiso es el 403 de siempre.
func SinPermiso() *Falla {
	return &Falla{Estado: http.StatusForbidden, Mensaje: "No tienes permiso para esta acción."}
}

// NoEncontrado es el 404: también para lo que es de otra bodega.
func NoEncontrado() *Falla {
	return &Falla{Estado: http.StatusNotFound, Mensaje: "No se encontró lo que buscas."}
}

// SinSesion es el 401.
func SinSesion(mensaje string) *Falla {
	return &Falla{Estado: http.StatusUnauthorized, Mensaje: mensaje}
}
