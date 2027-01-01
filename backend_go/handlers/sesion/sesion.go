// Package sesion es el ingreso de la app móvil y del panel web. La app recibe
// el token en la respuesta; el panel (panel: true) lo recibe en una cookie
// HttpOnly, fuera del alcance de JavaScript.
package sesion

import (
	"errors"
	"net/http"

	"go.laravel.com/auth"
	"go.laravel.com/cookie"
	"go.laravel.com/hash"
	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/acceso"
	"app/falla"
	"app/jwt"
	"app/models"
	"app/services"
)

const terminada = "La sesión terminó. Ingresa de nuevo."

type LoginForm struct {
	Email    string `json:"email" transform:"lowercase"`
	Password string `json:"password"`
	Panel    *bool  `json:"panel"`
	Recordar *bool  `json:"recordar"`
}

func (f *LoginForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Email, rule.Required, rule.Email).Label("correo"),
		rule.Field(&f.Password, rule.Required).Label("contraseña"),
	)
}

func Login(r *web.Request) *web.Response {
	form, err := r.Validate[LoginForm]()
	if err != nil {
		return web.Fail(err)
	}

	hallado, err := model.Query[models.User]().WhereEq("email", form.Email).First(r)
	usuario, err := auth.Found(&hallado, err)
	if err != nil {
		return web.Fail(err)
	}
	if usuario == nil || !hash.Check(form.Password, usuario.Password) {
		return web.Invalid("email", "El correo o la contraseña no son correctos.")
	}
	if err := acceso.Verificar(r, usuario); err != nil {
		return web.Fail(err)
	}

	panel := form.Panel != nil && *form.Panel
	if panel && !usuario.EsSuperAdmin() {
		return web.Fail(falla.Denegado("solo_administrador",
			"Este panel es solo para el administrador. Ingresa desde la aplicación."))
	}
	recordar := panel && form.Recordar != nil && *form.Recordar

	token, err := services.From(r).Sesiones.Emitir(r, usuario.ID, recordar)
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, usuario, token, panel, recordar)
}

// Refresh sirve también con el token recién vencido.
func Refresh(r *web.Request) *web.Response {
	token, datos, err := services.From(r).Sesiones.Renovar(r, acceso.Token(r))
	if errors.Is(err, jwt.ErrInvalido) {
		return web.Fail(falla.SinSesion(terminada))
	}
	if err != nil {
		return web.Fail(err)
	}

	hallado, err := model.Query[models.User]().Find(r, datos.Usuario)
	usuario, err := auth.Found(&hallado, err)
	if err != nil {
		return web.Fail(err)
	}
	if usuario == nil {
		return web.Fail(falla.SinSesion(terminada))
	}
	// Una bodega suspendida o vencida no puede alargar su acceso.
	if denegado := acceso.Verificar(r, usuario); denegado != nil {
		if err := services.From(r).Sesiones.Anular(r, token); err != nil {
			return web.Fail(err)
		}

		return web.Fail(denegado)
	}

	return responder(r, usuario, token, r.BearerToken() == "", datos.Recordar)
}

func Logout(r *web.Request) *web.Response {
	if err := services.From(r).Sesiones.Anular(r, acceso.Token(r)); err != nil {
		return web.Fail(err)
	}

	return web.NoContent().WithCookie(cookie.Forget(acceso.Cookie))
}

func responder(r *web.Request, u *models.User, token string, enCookie, recordar bool) *web.Response {
	usuario, err := presentar(r, u)
	if err != nil {
		return web.Fail(err)
	}
	if !enCookie {
		return web.JSON(map[string]any{
			"token": token, "tipo": "Bearer", "expira_en": int(services.From(r).Sesiones.TTL.Seconds()), "usuario": usuario,
		})
	}

	galleta := &http.Cookie{
		Name: acceso.Cookie, Value: token, Path: "/",
		HttpOnly: true, Secure: r.IsSecure(), SameSite: http.SameSiteStrictMode,
	}
	// Sin "recordar" la cookie se borra al cerrar el navegador.
	if recordar {
		galleta.MaxAge = int(services.From(r).Sesiones.Renovable.Seconds())
	}

	return web.JSON(map[string]any{"usuario": usuario}).WithCookie(galleta)
}
