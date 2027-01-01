// Package acceso decide quién entra y qué puede hacer.
package acceso

import (
	"context"
	"errors"
	"net/http"
	"slices"

	"go.laravel.com/auth"
	"go.laravel.com/date"
	"go.laravel.com/model"
	"go.laravel.com/web"

	"app/falla"
	"app/jwt"
	"app/models"
	"app/permisos"
	"app/planes"
	"app/services"
)

// Cookie donde el panel web guarda su token.
const Cookie = "token"

// Token sale de la cabecera Authorization o de la cookie del panel. Nunca de la
// dirección (?token=), que queda en historiales y registros.
func Token(r *web.Request) string {
	if token := r.BearerToken(); token != "" {
		return token
	}

	return r.CookieValue(Cookie)
}

// Usuario es la guardia: de quién es el token de la petición.
func Usuario(r *web.Request) (*models.User, error) {
	token := Token(r)
	if token == "" {
		return nil, nil
	}
	datos, err := services.From(r).Sesiones.Leer(r, token)
	if errors.Is(err, jwt.ErrInvalido) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	usuario, err := model.Query[models.User]().Find(r, datos.Usuario)

	return auth.Found(&usuario, err)
}

// Empresa es la bodega del usuario, o nil si no tiene.
func Empresa(ctx context.Context, u *models.User) (*models.Empresa, error) {
	if u.EmpresaID == nil {
		return nil, nil
	}
	empresa, err := model.Query[models.Empresa]().Find(ctx, *u.EmpresaID)

	return auth.Found(&empresa, err)
}

// AlDia dice si la bodega tiene un periodo de alquiler que cubre hoy.
func AlDia(ctx context.Context, empresaID int64) (bool, error) {
	hoy := date.Today(ctx)

	return model.Query[models.Suscripcion]().
		WhereEq("empresa_id", empresaID).
		Where("fecha_inicio", "<=", hoy).
		Where("fecha_fin", ">=", hoy).
		Exists(ctx)
}

// Verificar se revisa al entrar y en cada petición: al vencer el alquiler se
// corta el acceso.
func Verificar(ctx context.Context, u *models.User) error {
	if !u.EstaActivo() {
		return falla.Denegado("usuario_inactivo", "Tu usuario está desactivado.")
	}
	if u.EsSuperAdmin() {
		return nil
	}

	empresa, err := Empresa(ctx, u)
	if err != nil {
		return err
	}
	if empresa == nil {
		return falla.Denegado("sin_empresa", "Tu usuario no pertenece a ninguna empresa.")
	}
	if empresa.Estado != models.EmpresaActiva {
		return falla.Denegado("empresa_suspendida", "Tu empresa está suspendida. Comunícate con el proveedor.")
	}

	vigente, err := AlDia(ctx, empresa.ID)
	if err != nil {
		return err
	}
	if !vigente {
		return falla.Denegado("suscripcion_vencida", "El alquiler de tu empresa venció. Renuévalo para continuar.")
	}

	return nil
}

// El rol del empleado en su bodega, o nil si no se le asignó ninguno.
func rolDe(ctx context.Context, u *models.User) (*models.RolBodega, error) {
	if u.RolID == nil || u.EmpresaID == nil {
		return nil, nil
	}
	rol, err := model.Query[models.RolBodega]().WhereEq("empresa_id", *u.EmpresaID).Find(ctx, *u.RolID)

	return auth.Found(&rol, err)
}

// Permisos es lo que el usuario puede ver y hacer en su bodega.
func Permisos(ctx context.Context, u *models.User) ([]string, error) {
	lista := []string{}
	switch {
	case u.EsSuperAdmin():
	case u.EsDueno():
		lista = permisos.Todos()
	case u.RolID == nil:
		lista = permisos.SinRol()
	default:
		rol, err := rolDe(ctx, u)
		if err != nil {
			return nil, err
		}
		if rol != nil {
			lista = permisos.Completar(rol.Permisos.V)
		}
	}

	// Lo que el plan de la bodega no incluye no se ve ni se puede usar.
	empresa, err := Empresa(ctx, u)
	if err != nil || empresa == nil {
		return lista, err
	}

	return planes.Filtrar(empresa.Plan, lista), nil
}

func NombreDelRol(ctx context.Context, u *models.User) (string, error) {
	switch {
	case u.EsSuperAdmin():
		return "Superadministrador", nil
	case u.EsDueno():
		return "Dueño", nil
	}
	rol, err := rolDe(ctx, u)
	if err != nil || rol == nil {
		return "Vendedor", err
	}

	return rol.Nombre, nil
}

// Puede dice si el usuario tiene alguno de esos permisos.
func Puede(ctx context.Context, u *models.User, alguno ...string) (bool, error) {
	suyos, err := Permisos(ctx, u)

	return slices.ContainsFunc(alguno, func(p string) bool { return slices.Contains(suyos, p) }), err
}

// ProtegerCookie defiende contra CSRF a quien se identifica con la cookie: los
// cambios deben traer una cabecera que otro sitio web no puede añadir. La app
// móvil envía su token en Authorization y no se ve afectada. De paso, la API
// contesta siempre en JSON.
func ProtegerCookie(r *web.Request, next web.Next) *web.Response {
	r.Header.Set("Accept", "application/json")

	seguro := r.Method == http.MethodGet || r.Method == http.MethodHead || r.Method == http.MethodOptions
	if !seguro && r.BearerToken() == "" && r.CookieValue(Cookie) != "" && !r.IsAJAX() {
		return web.Fail(&falla.Falla{Estado: http.StatusForbidden, Mensaje: "Petición no permitida."})
	}

	return next(r)
}

// Vigente corta el paso si el usuario o su bodega ya no tienen acceso.
func Vigente(r *web.Request, next web.Next) *web.Response {
	if err := Verificar(r, models.CurrentUser(r)); err != nil {
		return web.Fail(err)
	}

	return next(r)
}

// Invitado lleva al panel a quien ya ingresó.
func Invitado(r *web.Request, next web.Next) *web.Response {
	usuario, err := Usuario(r)
	if err != nil {
		return web.Fail(err)
	}
	if usuario != nil {
		return web.Redirect("/admin")
	}

	return next(r)
}

// Rol deja pasar solo a ese tipo de usuario.
type Rol struct{ Tipos []string }

func (m Rol) Handle(r *web.Request, next web.Next) *web.Response {
	if !slices.Contains(m.Tipos, models.CurrentUser(r).Rol) {
		return web.Fail(falla.SinPermiso())
	}

	return next(r)
}

// Permiso deja pasar con tener uno de los permisos indicados.
type Permiso struct{ Alguno []string }

func (m Permiso) Handle(r *web.Request, next web.Next) *web.Response {
	suyos, err := Permisos(r, models.CurrentUser(r))
	if err != nil {
		return web.Fail(err)
	}
	if !slices.ContainsFunc(m.Alguno, func(p string) bool { return slices.Contains(suyos, p) }) {
		return web.Fail(falla.SinPermiso())
	}

	return next(r)
}

// Funcion deja pasar solo si el plan de la bodega la incluye (como "credito").
type Funcion struct{ Nombre string }

func (m Funcion) Handle(r *web.Request, next web.Next) *web.Response {
	empresa, err := Empresa(r, models.CurrentUser(r))
	if err != nil {
		return web.Fail(err)
	}
	if empresa != nil && !planes.Tiene(empresa.Plan, m.Nombre) {
		return web.Fail(falla.Denegado("plan_sin_funcion",
			"Tu plan "+planes.De(empresa.Plan).Nombre+" no incluye esta función. Pide cambiar de plan."))
	}

	return next(r)
}
