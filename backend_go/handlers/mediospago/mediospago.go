// Package mediospago responde las formas de pago de la bodega.
package mediospago

import (
	"net/http"
	"strings"

	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/acceso"
	"app/inquilino"
	"app/mediospago"
	"app/models"
	"app/respuesta"
)

// Index son los activos; con todos=1, también los apagados (para administrarlos).
func Index(r *web.Request) *web.Response {
	usuario := models.CurrentUser(r)
	todos := false
	switch r.URL.Query().Get("todos") {
	case "1", "true", "on", "yes":
		puede, err := acceso.Puede(r, usuario, "metodos-de-pago.ver")
		if err != nil {
			return web.Fail(err)
		}
		todos = puede
	}
	medios, err := mediospago.Listar(r, *usuario.EmpresaID, !todos)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(append([]models.MedioPago{}, medios...))
}

type Form struct {
	Nombre  string  `json:"nombre"`
	Tipo    string  `json:"tipo"`
	Detalle *string `json:"detalle"`
}

func (f *Form) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Nombre, rule.Required, rule.Max(60)).Label("nombre"),
		rule.Field(&f.Tipo, rule.Required, rule.In(models.TiposDePago...)).Label("tipo"),
		rule.Field(&f.Detalle, rule.Max(150)).Label("dato de pago"),
	)
}

func Store(r *web.Request) *web.Response {
	form, err := r.Validate[Form]()
	if err != nil {
		return web.Fail(err)
	}
	empresa := *models.CurrentUser(r).EmpresaID
	if err := mediospago.AsegurarPredeterminados(r, empresa); err != nil {
		return web.Fail(err)
	}
	nombre := strings.TrimSpace(form.Nombre)
	if err := mediospago.NombreLibre(r, empresa, nombre, 0); err != nil {
		return web.Fail(err)
	}
	medio := models.MedioPago{EmpresaID: empresa, Nombre: nombre, Tipo: form.Tipo, Detalle: form.Detalle, Activo: true}
	if err := model.Create(r, &medio); err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(medio).WithStatus(http.StatusCreated)
}

// El tipo no se cambia: lo ya cobrado depende de él.
type CambioForm struct {
	Nombre  validation.Sometimes[string]  `json:"nombre"`
	Detalle validation.Sometimes[*string] `json:"detalle"`
	Activo  validation.Sometimes[bool]    `json:"activo"`
}

func (f *CambioForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Nombre, rule.Required, rule.Max(60)).Label("nombre"),
		rule.Field(&f.Detalle, rule.Max(150)).Label("dato de pago"),
		rule.Field(&f.Activo, rule.Required).Label("activo"),
	)
}

func Update(r *web.Request) *web.Response {
	medio, err := inquilino.DeRuta[models.MedioPago](r, "medio")
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[CambioForm]()
	if err != nil {
		return web.Fail(err)
	}
	seApaga := form.Activo.Present && !form.Activo.Value
	if form.Nombre.Present {
		nombre := strings.TrimSpace(form.Nombre.Value)
		if err := mediospago.NombreLibre(r, medio.EmpresaID, nombre, medio.ID); err != nil {
			return web.Fail(err)
		}
		medio.Nombre = nombre
	}
	// Sin efectivo no habría con qué cobrar en la caja.
	if seApaga && medio.Tipo == models.Efectivo {
		otro, err := mediospago.HayOtroEfectivo(r, medio)
		if err != nil {
			return web.Fail(err)
		}
		if !otro {
			return web.Invalid("activo", "Deja al menos un medio de pago en efectivo.")
		}
	}
	if form.Detalle.Present {
		medio.Detalle = form.Detalle.Value
	}
	if form.Activo.Present {
		medio.Activo = form.Activo.Value
	}
	if err := model.Save(r, medio); err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(medio)
}

func Destroy(r *web.Request) *web.Response {
	medio, err := inquilino.DeRuta[models.MedioPago](r, "medio")
	if err != nil {
		return web.Fail(err)
	}
	usado, err := mediospago.EnUso(r, medio.ID)
	if err != nil {
		return web.Fail(err)
	}
	if usado {
		return web.Invalid("medio", "Ya se usó para cobrar: apágalo en su lugar.")
	}
	if medio.Tipo == models.Efectivo {
		otro, err := mediospago.HayOtroEfectivo(r, medio)
		if err != nil {
			return web.Fail(err)
		}
		if !otro {
			return web.Invalid("medio", "Deja al menos un medio de pago en efectivo.")
		}
	}
	if err := model.Delete(r, medio); err != nil {
		return web.Fail(err)
	}

	return web.NoContent()
}
