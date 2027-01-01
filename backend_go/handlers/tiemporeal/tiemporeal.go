// Package tiemporeal da a la app lo que necesita para escuchar los cambios de
// su bodega en vivo.
package tiemporeal

import (
	"fmt"
	"net/url"
	"strconv"

	"go.laravel.com/config"
	"go.laravel.com/web"

	"app/models"
	"app/respuesta"
)

type conexion struct {
	Clave  string `json:"clave"`
	Puerto int    `json:"puerto"`
	Seguro bool   `json:"seguro"`
	Canal  string `json:"canal"`
}

// Show responde data null si el tiempo real no está configurado.
func Show(r *web.Request) *web.Response {
	avisos := config.From(r).Broadcasting
	reverb := avisos.Connections["reverb"]
	usuario := models.CurrentUser(r)
	if avisos.Connection != "reverb" || reverb.Key == "" || usuario.EmpresaID == nil {
		return respuesta.Data(nil)
	}
	direccion, err := url.Parse(reverb.URL)
	if err != nil {
		return web.Fail(err)
	}
	puerto, err := strconv.Atoi(direccion.Port())
	if err != nil {
		return web.Fail(fmt.Errorf("tiempo real: la dirección de Reverb no tiene puerto: %w", err))
	}

	// El servidor es el mismo de la API: la app solo necesita puerto y clave.
	// La clave de la aplicación es pública; el canal privado pide permiso.
	return respuesta.Data(conexion{
		Clave: reverb.Key, Puerto: puerto, Seguro: direccion.Scheme == "https",
		Canal: fmt.Sprintf("private-empresa.%d", *usuario.EmpresaID),
	})
}
