// Package roles son los roles que cada bodega arma para sus empleados.
package roles

import (
	"database/sql"
	"errors"
	"net/http"

	"go.laravel.com/db"
	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/falla"
	"app/inquilino"
	"app/models"
	"app/permisos"
)

type salida struct {
	ID       int64    `json:"id"`
	Nombre   string   `json:"nombre"`
	Permisos []string `json:"permisos"`
	Usuarios int64    `json:"usuarios"`
}

type Form struct {
	Nombre   string   `json:"nombre"`
	Permisos []string `json:"permisos"`
}

func (f *Form) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Nombre, rule.Required, rule.Max(60)).Label("nombre"),
		rule.Field(&f.Permisos, rule.Required.Message("Marca al menos un permiso."),
			rule.Each(rule.In(permisos.Todos()...))).Label("permisos"),
	)
}

// Permisos son las pantallas y acciones que se pueden repartir.
func Permisos(*web.Request) *web.Response {
	return web.JSON(map[string]any{"data": permisos.Catalogo()})
}

func Index(r *web.Request) *web.Response {
	roles, err := inquilino.Consulta[models.RolBodega](r).OrderBy("nombre").Get(r)
	if err != nil {
		return web.Fail(err)
	}

	lista := make([]salida, 0, len(roles))
	for _, rol := range roles {
		fila, err := presentar(r, &rol)
		if err != nil {
			return web.Fail(err)
		}
		lista = append(lista, fila)
	}

	return web.JSON(map[string]any{"data": lista})
}

func Store(r *web.Request) *web.Response {
	form, err := r.Validate[Form]()
	if err != nil {
		return web.Fail(err)
	}
	if repetido, err := existe(r, form.Nombre, 0); err != nil {
		return web.Fail(err)
	} else if repetido {
		return web.Invalid("nombre", "Ya existe un rol con ese nombre.")
	}

	rol := models.RolBodega{
		EmpresaID: inquilino.Empresa(r, 0),
		Nombre:    form.Nombre,
		Permisos:  db.JSON[[]string]{V: permisos.Completar(form.Permisos)},
	}
	if err := model.Create(r, &rol); err != nil {
		return web.Fail(err)
	}

	return responder(r, &rol).WithStatus(http.StatusCreated)
}

func Update(r *web.Request) *web.Response {
	rol, err := buscar(r)
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[Form]()
	if err != nil {
		return web.Fail(err)
	}
	if repetido, err := existe(r, form.Nombre, rol.ID); err != nil {
		return web.Fail(err)
	} else if repetido {
		return web.Invalid("nombre", "Ya existe un rol con ese nombre.")
	}

	rol.Nombre, rol.Permisos = form.Nombre, db.JSON[[]string]{V: permisos.Completar(form.Permisos)}
	if err := model.Save(r, rol); err != nil {
		return web.Fail(err)
	}

	return responder(r, rol)
}

func Destroy(r *web.Request) *web.Response {
	rol, err := buscar(r)
	if err != nil {
		return web.Fail(err)
	}
	enUso, err := model.Query[models.User]().WhereEq("rol_id", rol.ID).Exists(r)
	if err != nil {
		return web.Fail(err)
	}
	if enUso {
		return web.Invalid("rol", "Hay usuarios con este rol. Cámbiales el rol antes de borrarlo.")
	}
	if err := model.Delete(r, rol); err != nil {
		return web.Fail(err)
	}

	return web.NoContent()
}

// El de otra bodega es como si no existiera.
func buscar(r *web.Request) (*models.RolBodega, error) {
	id, err := r.PathInt("rol")
	if err != nil {
		return nil, falla.NoEncontrado()
	}
	rol, err := inquilino.Consulta[models.RolBodega](r).Find(r, id)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, falla.NoEncontrado()
	}

	return &rol, err
}

func existe(r *web.Request, nombre string, excepto int64) (bool, error) {
	return inquilino.Consulta[models.RolBodega](r).
		WhereEq("nombre", nombre).
		Where("id", "<>", excepto).
		Exists(r)
}

func presentar(r *web.Request, rol *models.RolBodega) (salida, error) {
	usuarios, err := model.Query[models.User]().WhereEq("rol_id", rol.ID).Count(r)

	return salida{ID: rol.ID, Nombre: rol.Nombre, Permisos: rol.Permisos.V, Usuarios: int64(usuarios)}, err
}

func responder(r *web.Request, rol *models.RolBodega) *web.Response {
	fila, err := presentar(r, rol)
	if err != nil {
		return web.Fail(err)
	}

	return web.JSON(map[string]any{"data": fila})
}
