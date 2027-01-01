// Package contactos atiende clientes y proveedores.
package contactos

import (
	"net/http"

	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/contactos"
	"app/falla"
	"app/inquilino"
	"app/models"
	"app/respuesta"
)

type salida struct {
	ID            int64    `json:"id"`
	Nombre        string   `json:"nombre"`
	Documento     *string  `json:"documento"`
	Telefono      *string  `json:"telefono"`
	Direccion     *string  `json:"direccion"`
	LimiteCredito *float64 `json:"limite_credito"`
}

func presentar(c models.Contacto) salida {
	return salida{c.ID, c.Nombre, c.Documento, c.Telefono, c.Direccion, c.LimiteCredito}
}

type Filtro struct {
	Buscar    *string `json:"buscar"`
	PorPagina *int    `json:"por_pagina"`
}

func (f *Filtro) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Buscar, rule.Max(100)),
		rule.Field(&f.PorPagina, rule.Between(1, 200)).Label("por pagina"),
	)
}

// Lo que no se envía al editar se queda como está.
type Form struct {
	Nombre    string                        `json:"nombre"`
	Documento validation.Sometimes[*string] `json:"documento"`
	Telefono  validation.Sometimes[*string] `json:"telefono"`
	Direccion validation.Sometimes[*string] `json:"direccion"`
}

func (f *Form) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Nombre, rule.Required, rule.Max(150)),
		rule.Field(&f.Documento, rule.DigitsBetween(8, 11)),
		rule.Field(&f.Telefono, rule.Max(20), rule.Regex(`^[0-9 +()-]+$`)),
		rule.Field(&f.Direccion, rule.Max(255)),
	)
}

func (f *Form) aplicar(c *models.Contacto) {
	c.Nombre = f.Nombre
	if v, enviado := f.Documento.Get(); enviado {
		c.Documento = v
	}
	if v, enviado := f.Telefono.Get(); enviado {
		c.Telefono = v
	}
	if v, enviado := f.Direccion.Get(); enviado {
		c.Direccion = v
	}
}

func listar(tipo string) web.Handler {
	return func(r *web.Request) *web.Response {
		filtro, err := respuesta.Filtros[Filtro](r)
		if err != nil {
			return web.Fail(err)
		}
		consulta := inquilino.Consulta[models.Contacto](r).WhereEq("tipo", tipo).WhereEq("activo", true)
		if filtro.Buscar != nil && *filtro.Buscar != "" {
			texto := *filtro.Buscar
			consulta = consulta.WhereGroup(func(q *model.Builder[models.Contacto]) *model.Builder[models.Contacto] {
				por := func(columna string) func(*model.Builder[models.Contacto]) *model.Builder[models.Contacto] {
					return func(c *model.Builder[models.Contacto]) *model.Builder[models.Contacto] {
						return c.WhereContains(columna, texto)
					}
				}

				return q.WhereContains("nombre", texto).OrWhereGroup(por("documento")).OrWhereGroup(por("telefono"))
			})
		}
		por := 100
		if filtro.PorPagina != nil {
			por = *filtro.PorPagina
		}
		pagina, err := consulta.OrderBy("nombre").Paginate(r, r.Page(por))
		if err != nil {
			return web.Fail(err)
		}
		var filas []salida
		for _, c := range pagina.Items() {
			filas = append(filas, presentar(c))
		}

		return respuesta.Pagina(pagina, filas, nil)
	}
}

func crear(tipo string) web.Handler {
	return func(r *web.Request) *web.Response {
		form, err := r.Validate[Form]()
		if err != nil {
			return web.Fail(err)
		}
		contacto := models.Contacto{EmpresaID: *models.CurrentUser(r).EmpresaID, Tipo: tipo, Activo: true}
		form.aplicar(&contacto)
		if err := contactos.ExigirDocumentoLibre(r, tipo, contacto.Documento, 0); err != nil {
			return web.Fail(err)
		}
		if err := model.Create(r, &contacto); err != nil {
			return web.Fail(err)
		}

		return respuesta.Data(presentar(contacto)).WithStatus(http.StatusCreated)
	}
}

// Por la ruta de clientes no se toca a un proveedor.
func deRuta(r *web.Request, tipo string) (*models.Contacto, error) {
	contacto, err := inquilino.DeRuta[models.Contacto](r, "contacto")
	if err == nil && contacto.Tipo != tipo {
		err = falla.NoEncontrado()
	}

	return contacto, err
}

func actualizar(tipo string) web.Handler {
	return func(r *web.Request) *web.Response {
		contacto, err := deRuta(r, tipo)
		if err != nil {
			return web.Fail(err)
		}
		form, err := r.Validate[Form]()
		if err != nil {
			return web.Fail(err)
		}
		form.aplicar(contacto)
		if err := contactos.ExigirDocumentoLibre(r, tipo, contacto.Documento, contacto.ID); err != nil {
			return web.Fail(err)
		}
		if err := model.Save(r, contacto); err != nil {
			return web.Fail(err)
		}

		return respuesta.Data(presentar(*contacto))
	}
}

func eliminar(tipo string) web.Handler {
	return func(r *web.Request) *web.Response {
		contacto, err := deRuta(r, tipo)
		if err != nil {
			return web.Fail(err)
		}
		if err := contactos.Eliminar(r, contacto); err != nil {
			return web.Fail(err)
		}

		return web.NoContent()
	}
}

// Acciones son las cuatro de un tipo de contacto.
type Acciones struct {
	Index, Store, Update, Destroy web.Handler
}

// De son las acciones de "cliente" o "proveedor".
func De(tipo string) Acciones {
	return Acciones{listar(tipo), crear(tipo), actualizar(tipo), eliminar(tipo)}
}
