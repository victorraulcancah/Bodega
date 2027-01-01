// Package clasificaciones son las marcas y categorías de cada bodega.
package clasificaciones

import (
	"database/sql"
	"errors"
	"net/http"
	"strings"

	"go.laravel.com/db"
	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/inquilino"
	"app/models"
	"app/respuesta"
)

var tipos = []string{"marca", "categoria"}

type salida struct {
	ID      int64     `json:"id"`
	Tipo    string    `json:"tipo"`
	PadreID *int64    `json:"padre_id"`
	Nombre  string    `json:"nombre"`
	Hijas   *[]salida `json:"hijas,omitzero"`
}

func presentar(c models.Clasificacion) salida {
	return salida{ID: c.ID, Tipo: c.Tipo, PadreID: c.PadreID, Nombre: c.Nombre}
}

type Filtro struct {
	Tipo string `json:"tipo"`
}

func (f *Filtro) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Tipo, rule.Required, rule.In(tipos...)).Label("tipo"))
}

// Index es el árbol: cada principal con sus hijas.
func Index(r *web.Request) *web.Response {
	filtro, err := respuesta.Filtros[Filtro](r)
	if err != nil {
		return web.Fail(err)
	}
	todas, err := inquilino.Consulta[models.Clasificacion](r).WhereEq("tipo", filtro.Tipo).OrderBy("nombre").Get(r)
	if err != nil {
		return web.Fail(err)
	}
	hijas := map[int64][]salida{}
	for _, c := range todas {
		if c.PadreID != nil {
			hijas[*c.PadreID] = append(hijas[*c.PadreID], presentar(c))
		}
	}
	lista := []salida{}
	for _, c := range todas {
		if c.PadreID == nil {
			fila := presentar(c)
			suyas := append([]salida{}, hijas[c.ID]...)
			fila.Hijas = &suyas
			lista = append(lista, fila)
		}
	}

	return respuesta.Data(lista)
}

type Form struct {
	Tipo    string `json:"tipo"`
	Nombre  string `json:"nombre"`
	PadreID *int64 `json:"padre_id"`
}

func (f *Form) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Tipo, rule.Required, rule.In(tipos...)).Label("tipo"),
		rule.Field(&f.Nombre, rule.Required, rule.Max(80)).Label("nombre"),
	)
}

// Store responde 201 si se creó y 200 si ya existía.
func Store(r *web.Request) *web.Response {
	form, err := r.Validate[Form]()
	if err != nil {
		return web.Fail(err)
	}
	nombre := strings.TrimSpace(form.Nombre)
	if form.PadreID != nil {
		padre, err := inquilino.Consulta[models.Clasificacion](r).Find(r, *form.PadreID)
		if err != nil && !errors.Is(err, sql.ErrNoRows) {
			return web.Fail(err)
		}
		if err != nil || padre.Tipo != form.Tipo || padre.PadreID != nil {
			return web.Invalid("padre_id", "La opción elegida no es válida.")
		}
	}

	existente, err := porNombre(r, form.Tipo, form.PadreID, nombre)
	if err != nil {
		return web.Fail(err)
	}
	if existente != nil {
		return respuesta.Data(presentar(*existente))
	}
	nueva := models.Clasificacion{
		EmpresaID: inquilino.Empresa(r, 0), Tipo: form.Tipo, PadreID: form.PadreID, Nombre: nombre,
	}
	if err := model.Create(r, &nueva); err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(presentar(nueva)).WithStatus(http.StatusCreated)
}

type NombreForm struct {
	Nombre string `json:"nombre"`
}

func (f *NombreForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Nombre, rule.Required, rule.Max(80)).Label("nombre"))
}

func Update(r *web.Request) *web.Response {
	c, err := inquilino.DeRuta[models.Clasificacion](r, "clasificacion")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[NombreForm]()
	if err != nil {
		return web.Fail(err)
	}
	nombre := strings.TrimSpace(form.Nombre)
	otra, err := porNombre(r, c.Tipo, c.PadreID, nombre)
	if err != nil {
		return web.Fail(err)
	}
	if otra != nil && otra.ID != c.ID {
		return web.Invalid("nombre", "Ya existe una con ese nombre.")
	}
	if _, err := inquilino.Consulta[models.Clasificacion](r).WhereEq("id", c.ID).
		Update(r, db.Values{"nombre": nombre}); err != nil {
		return web.Fail(err)
	}
	c.Nombre = nombre

	return respuesta.Data(presentar(*c))
}

func Destroy(r *web.Request) *web.Response {
	c, err := inquilino.DeRuta[models.Clasificacion](r, "clasificacion")
	if err != nil {
		return web.Fail(err)
	}
	ids, err := inquilino.Consulta[models.Clasificacion](r).WhereEq("padre_id", c.ID).Pluck[int64](r, "id")
	if err != nil {
		return web.Fail(err)
	}
	ids = append(ids, c.ID)
	enUso, err := inquilino.Consulta[models.Producto](r).
		WhereGroup(func(q *model.Builder[models.Producto]) *model.Builder[models.Producto] {
			for _, columna := range []string{"categoria_id", "subcategoria_id", "marca_id", "submarca_id"} {
				q = q.OrWhereGroup(func(g *model.Builder[models.Producto]) *model.Builder[models.Producto] {
					return g.WhereIn(columna, ids)
				})
			}

			return q
		}).Exists(r)
	if err != nil {
		return web.Fail(err)
	}
	if enUso {
		return web.Invalid("clasificacion", "Hay productos que la usan: cámbialos antes de borrarla.")
	}
	if err := model.Delete(r, c); err != nil {
		return web.Fail(err)
	}

	return web.NoContent()
}

// La base compara sin distinguir mayúsculas.
func porNombre(r *web.Request, tipo string, padre *int64, nombre string) (*models.Clasificacion, error) {
	consulta := inquilino.Consulta[models.Clasificacion](r).WhereEq("tipo", tipo).WhereEq("nombre", nombre)
	if padre == nil {
		consulta = consulta.WhereNull("padre_id")
	} else {
		consulta = consulta.WhereEq("padre_id", *padre)
	}
	c, err := consulta.First(r)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}

	return &c, err
}
