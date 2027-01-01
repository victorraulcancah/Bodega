// Package contactos son los clientes y proveedores de cada bodega.
package contactos

import (
	"context"
	"database/sql"
	"errors"
	"strings"

	"go.laravel.com/model"

	"app/falla"
	"app/inquilino"
	"app/models"
)

// Exigir es el contacto elegido; si no es de la bodega, falla en ese campo.
func Exigir(ctx context.Context, tipo string, id int64, campo string) (*models.Contacto, error) {
	contacto, err := inquilino.Consulta[models.Contacto](ctx).WhereEq("tipo", tipo).Find(ctx, id)
	if errors.Is(err, sql.ErrNoRows) {
		mensaje := "Ese proveedor no existe."
		if tipo == models.Cliente {
			mensaje = "Ese cliente no existe."
		}

		return nil, falla.Campo(campo, mensaje)
	}

	return &contacto, err
}

// Reconocer busca a quien ya se atendió, por documento o nombre, o lo registra.
func Reconocer(ctx context.Context, usuario *models.User, tipo, nombre, documento, direccion string) (*models.Contacto, error) {
	nombre, documento = strings.TrimSpace(nombre), strings.TrimSpace(documento)
	// "00000000" es "sin documento" en una boleta.
	if documento == "00000000" {
		documento = ""
	}

	conocido, err := buscar(ctx, tipo, "documento", documento)
	if err != nil {
		return nil, err
	}
	if conocido == nil {
		if conocido, err = buscar(ctx, tipo, "nombre", nombre); err != nil {
			return nil, err
		}
	}
	// Dos personas con el mismo nombre y distinto documento son dos.
	if conocido != nil && documento != "" && conocido.Documento != nil && *conocido.Documento != documento {
		conocido = nil
	}

	if conocido == nil {
		nuevo := models.Contacto{
			EmpresaID: *usuario.EmpresaID, Tipo: tipo, Nombre: nombre,
			Documento: opcional(documento), Direccion: opcional(direccion), Activo: true,
		}

		return &nuevo, model.Create(ctx, &nuevo)
	}

	conocido.Activo = true
	if conocido.Documento == nil {
		conocido.Documento = opcional(documento)
	}
	if conocido.Direccion == nil {
		conocido.Direccion = opcional(direccion)
	}

	return conocido, model.Save(ctx, conocido)
}

// La base compara sin distinguir mayúsculas. Vacío no encuentra a nadie.
func buscar(ctx context.Context, tipo, columna, valor string) (*models.Contacto, error) {
	if valor == "" {
		return nil, nil
	}
	contacto, err := inquilino.Consulta[models.Contacto](ctx).
		WhereEq("tipo", tipo).WhereEq(columna, valor).OrderByDesc("activo").OrderBy("id").First(ctx)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}

	return &contacto, err
}

func opcional(texto string) *string {
	if texto == "" {
		return nil
	}

	return &texto
}
