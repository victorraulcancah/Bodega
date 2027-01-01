// Package usuarios son los empleados que el dueño registra en su bodega.
package usuarios

import (
	"database/sql"
	"errors"
	"fmt"
	"net/http"

	"go.laravel.com/db"
	"go.laravel.com/hash"
	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/acceso"
	"app/falla"
	"app/inquilino"
	"app/models"
	"app/planes"
)

type salida struct {
	ID        int64  `json:"id"`
	Name      string `json:"name"`
	Email     string `json:"email"`
	EsDueno   bool   `json:"es_dueno"`
	RolID     *int64 `json:"rol_id"`
	RolNombre string `json:"rol_nombre"`
	Activo    bool   `json:"activo"`
}

func Index(r *web.Request) *web.Response {
	dueno := models.CurrentUser(r)
	usuarios, err := model.Query[models.User]().
		WhereEq("empresa_id", *dueno.EmpresaID).
		OrderByRaw("rol = 'dueno' desc").
		OrderBy("name").
		Get(r)
	if err != nil {
		return web.Fail(err)
	}

	lista := make([]salida, 0, len(usuarios))
	for _, u := range usuarios {
		fila, err := presentar(r, &u)
		if err != nil {
			return web.Fail(err)
		}
		lista = append(lista, fila)
	}

	return web.JSON(map[string]any{"data": lista})
}

type NuevoForm struct {
	Name     string `json:"name"`
	Email    string `json:"email" transform:"lowercase"`
	Password string `json:"password"`
	RolID    *int64 `json:"rol_id"`
}

func (f *NuevoForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Name, rule.Required, rule.Max(255)).Label("nombre"),
		rule.Field(&f.Email, rule.Required, rule.Email, rule.Max(255), rule.Unique("users", "email")).Label("correo"),
		rule.Field(&f.Password, rule.Required, rule.Min(8)).Label("contraseña"),
		rule.Field(&f.RolID, rule.Required).Label("rol"),
	)
}

func Store(r *web.Request) *web.Response {
	form, err := r.Validate[NuevoForm]()
	if err != nil {
		return web.Fail(err)
	}
	if rechazo := rolPropio(r, *form.RolID); rechazo != nil {
		return rechazo
	}
	dueno := models.CurrentUser(r)
	if err := exigirLugar(r, dueno); err != nil {
		return web.Fail(err)
	}

	clave, err := hash.Make(r, form.Password)
	if err != nil {
		return web.Fail(err)
	}
	// El tipo y la bodega no los elige quien envía los datos.
	activo := true
	usuario := models.User{
		EmpresaID: dueno.EmpresaID, Rol: models.Vendedor, RolID: form.RolID, Activo: &activo,
		Name: form.Name, Email: form.Email, Password: clave,
	}
	if err := model.Create(r, &usuario); err != nil {
		return web.Fail(err)
	}

	return responder(r, &usuario).WithStatus(http.StatusCreated)
}

type CambioForm struct {
	Name     validation.Sometimes[string] `json:"name"`
	RolID    validation.Sometimes[int64]  `json:"rol_id"`
	Activo   validation.Sometimes[bool]   `json:"activo"`
	Password *string                      `json:"password"`
}

func (f *CambioForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Name, rule.Required, rule.Max(255)).Label("nombre"),
		rule.Field(&f.RolID, rule.Required).Label("rol"),
		rule.Field(&f.Password, rule.Min(8)).Label("contraseña"),
	)
}

func Update(r *web.Request) *web.Response {
	dueno := models.CurrentUser(r)
	usuario, err := buscar(r, dueno)
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[CambioForm]()
	if err != nil {
		return web.Fail(err)
	}
	if usuario.Rol != models.Vendedor {
		return web.Invalid("usuario", "La cuenta del dueño no se cambia aquí.")
	}

	cambios := db.Values{}
	if nombre, viene := form.Name.Get(); viene {
		cambios["name"] = nombre
	}
	if rol, viene := form.RolID.Get(); viene {
		if rechazo := rolPropio(r, rol); rechazo != nil {
			return rechazo
		}
		cambios["rol_id"] = rol
	}
	if activo, viene := form.Activo.Get(); viene {
		// Volver a activar a alguien también ocupa un lugar del plan.
		if activo && !usuario.EstaActivo() {
			if err := exigirLugar(r, dueno); err != nil {
				return web.Fail(err)
			}
		}
		cambios["activo"] = activo
	}
	if form.Password != nil {
		clave, err := hash.Make(r, *form.Password)
		if err != nil {
			return web.Fail(err)
		}
		cambios["password"] = clave
	}
	if len(cambios) > 0 {
		if err := model.Update(r, usuario, cambios); err != nil {
			return web.Fail(err)
		}
	}

	actualizado, err := model.Query[models.User]().Find(r, usuario.ID)
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, &actualizado)
}

// El de otra bodega es como si no existiera.
func buscar(r *web.Request, dueno *models.User) (*models.User, error) {
	id, err := r.PathInt("usuario")
	if err != nil {
		return nil, falla.NoEncontrado()
	}
	usuario, err := model.Query[models.User]().WhereEq("empresa_id", *dueno.EmpresaID).Find(r, id)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, falla.NoEncontrado()
	}

	return &usuario, err
}

// La búsqueda solo ve los roles de la bodega de quien pregunta.
func rolPropio(r *web.Request, id int64) *web.Response {
	hay, err := inquilino.Consulta[models.RolBodega](r).WhereEq("id", id).Exists(r)
	if err != nil {
		return web.Fail(err)
	}
	if !hay {
		return web.Invalid("rol_id", "Elige un rol de tu bodega.")
	}

	return nil
}

func exigirLugar(r *web.Request, dueno *models.User) error {
	empresa, err := acceso.Empresa(r, dueno)
	if err != nil {
		return err
	}
	usados, err := model.Query[models.User]().WhereEq("empresa_id", empresa.ID).WhereEq("activo", true).Count(r)
	if err != nil {
		return err
	}
	plan := planes.De(empresa.Plan)
	if limite := plan.Limites["usuarios"]; int(usados) >= limite {
		return falla.Denegado("limite_plan", fmt.Sprintf(
			"Tu plan %s permite hasta %d usuarios. Pide cambiar de plan para agregar más.", plan.Nombre, limite))
	}

	return nil
}

func presentar(r *web.Request, u *models.User) (salida, error) {
	nombre, err := acceso.NombreDelRol(r, u)

	return salida{
		ID: u.ID, Name: u.Name, Email: u.Email, EsDueno: u.EsDueno(),
		RolID: u.RolID, RolNombre: nombre, Activo: u.EstaActivo(),
	}, err
}

func responder(r *web.Request, u *models.User) *web.Response {
	fila, err := presentar(r, u)
	if err != nil {
		return web.Fail(err)
	}

	return web.JSON(map[string]any{"data": fila})
}
