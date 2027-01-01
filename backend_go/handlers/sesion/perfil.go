package sesion

import (
	"go.laravel.com/db"
	"go.laravel.com/hash"
	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/models"
)

func Show(r *web.Request) *web.Response {
	return perfil(r, models.CurrentUser(r))
}

func perfil(r *web.Request, u *models.User) *web.Response {
	usuario, err := presentar(r, u)
	if err != nil {
		return web.Fail(err)
	}

	return web.JSON(map[string]any{"data": usuario})
}

type PerfilForm struct {
	Name string `json:"name"`
}

func (f *PerfilForm) Rules() validation.Rules {
	return validation.For(f, rule.Field(&f.Name, rule.Required, rule.Max(255)).Label("nombre"))
}

func Update(r *web.Request) *web.Response {
	form, err := r.Validate[PerfilForm]()
	if err != nil {
		return web.Fail(err)
	}
	id := models.CurrentUser(r).ID
	if err := model.Update(r, models.CurrentUser(r), db.Values{"name": form.Name}); err != nil {
		return web.Fail(err)
	}
	actualizado, err := model.Query[models.User]().Find(r, id)
	if err != nil {
		return web.Fail(err)
	}

	return perfil(r, &actualizado)
}

type ClaveForm struct {
	Actual   string `json:"actual"`
	Password string `json:"password"`
}

func (f *ClaveForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Actual, rule.Required).Label("actual"),
		rule.Field(&f.Password, rule.Required,
			rule.Min(8).Message("La contraseña nueva debe tener al menos :min caracteres.")).Label("contraseña"),
	)
}

// Password cambia la contraseña. Aunque alguien tenga el teléfono abierto,
// necesita la actual.
func Password(r *web.Request) *web.Response {
	form, err := r.Validate[ClaveForm]()
	if err != nil {
		return web.Fail(err)
	}
	usuario := models.CurrentUser(r)
	if !hash.Check(form.Actual, usuario.Password) {
		return web.Invalid("actual", "La contraseña actual no es correcta.")
	}
	if form.Password == form.Actual {
		return web.Invalid("password", "La contraseña nueva debe ser distinta.")
	}

	clave, err := hash.Make(r, form.Password)
	if err != nil {
		return web.Fail(err)
	}
	if err := model.Update(r, usuario, db.Values{"password": clave}); err != nil {
		return web.Fail(err)
	}

	return web.NoContent()
}
