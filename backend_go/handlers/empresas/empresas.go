package empresas

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"strconv"

	"go.laravel.com/date"
	"go.laravel.com/db"
	"go.laravel.com/hash"
	"go.laravel.com/inertia"
	"go.laravel.com/model"
	"go.laravel.com/numeric"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/avisos"
	"app/falla"
	"app/models"
	"app/plan"
	"app/planes"
	"app/respuesta"
)

var situaciones = []string{"vigente", "por_vencer", "vencida", "suspendida"}

// Pagina es la lista del panel.
func Pagina(*web.Request) *web.Response {
	return inertia.Render("Admin/Empresas/Index", inertia.Props{})
}

// PaginaDetalle es la de una bodega.
func PaginaDetalle(r *web.Request) *web.Response {
	id, err := r.PathInt("empresa")
	if err != nil {
		return web.Fail(err)
	}

	return inertia.Render("Admin/Empresas/Show", inertia.Props{"empresaId": id})
}

// filtrar deja las de esa situación. "vigente" no incluye las que están por
// vencer, para que las cuatro no se superpongan.
func filtrar(ctx context.Context, q *model.Builder[models.Empresa], situacion string) *model.Builder[models.Empresa] {
	if situacion == "suspendida" {
		return q.WhereEq("estado", models.EmpresaSuspendida)
	}
	hoy := date.Today(ctx)
	limite := hoy.AddDays(models.DiasAviso)
	alDia := func(s *model.Builder[models.Suscripcion]) *model.Builder[models.Suscripcion] {
		return s.Where("fecha_inicio", "<=", hoy).Where("fecha_fin", ">=", hoy)
	}
	pasaElAviso := func(s *model.Builder[models.Suscripcion]) *model.Builder[models.Suscripcion] {
		return s.Where("fecha_fin", ">", limite)
	}
	q = q.WhereEq("estado", models.EmpresaActiva)

	switch situacion {
	case "vencida":
		return q.DoesntHaveWhere("suscripciones", alDia)
	case "por_vencer":
		return q.HasWhere("suscripciones", alDia).DoesntHaveWhere("suscripciones", pasaElAviso)
	}

	return q.HasWhere("suscripciones", alDia).HasWhere("suscripciones", pasaElAviso)
}

type Filtro struct {
	Buscar    *string `json:"buscar"`
	Situacion *string `json:"situacion"`
	PorPagina *int    `json:"por_pagina"`
}

func (f *Filtro) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Buscar, rule.Max(100)),
		rule.Field(&f.Situacion, rule.In(situaciones...)),
		rule.Field(&f.PorPagina, rule.Between(1, 100)).Label("por pagina"),
	)
}

func Index(r *web.Request) *web.Response {
	filtro, err := respuesta.Filtros[Filtro](r)
	if err != nil {
		return web.Fail(err)
	}
	consulta := model.Query[models.Empresa]()
	if filtro.Buscar != nil && *filtro.Buscar != "" {
		texto := *filtro.Buscar
		consulta = consulta.WhereGroup(func(q *model.Builder[models.Empresa]) *model.Builder[models.Empresa] {
			return q.WhereContains("nombre", texto).
				OrWhereGroup(func(g *model.Builder[models.Empresa]) *model.Builder[models.Empresa] {
					return g.WhereContains("ruc", texto)
				})
		})
	}
	if filtro.Situacion != nil {
		consulta = filtrar(r, consulta, *filtro.Situacion)
	}
	por := 15
	if filtro.PorPagina != nil {
		por = *filtro.PorPagina
	}
	pagina, err := consulta.OrderByDesc("id").Paginate(r, r.Page(por))
	if err != nil {
		return web.Fail(err)
	}
	filas, err := presentar(r, pagina.Items())
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Pagina(pagina, filas, nil)
}

// Resumen cuenta cuántas hay en cada situación.
func Resumen(r *web.Request) *web.Response {
	total, err := model.Query[models.Empresa]().Count(r)
	if err != nil {
		return web.Fail(err)
	}
	resumen := map[string]int{"total": total}
	for _, situacion := range situaciones {
		n, err := filtrar(r, model.Query[models.Empresa](), situacion).Count(r)
		if err != nil {
			return web.Fail(err)
		}
		resumen[situacion] = n
	}

	return respuesta.Data(resumen)
}

// Responde la empresa recién leída; conUso añade lo gastado del plan.
func responder(r *web.Request, id int64, conUso bool) *web.Response {
	empresa, err := model.Query[models.Empresa]().Find(r, id)
	if err != nil {
		return web.Fail(err)
	}
	filas, err := presentar(r, []models.Empresa{empresa})
	if err != nil {
		return web.Fail(err)
	}
	if conUso {
		filas[0].UsoPlan, err = plan.De(r, &empresa)
		if err != nil {
			return web.Fail(err)
		}
	}

	return respuesta.Data(filas[0])
}

func deRuta(r *web.Request) (*models.Empresa, error) {
	id, err := r.PathInt("empresa")
	if err != nil {
		return nil, err
	}
	empresa, err := model.Query[models.Empresa]().Find(r, int64(id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, falla.NoEncontrado()
	}

	return &empresa, err
}

func Show(r *web.Request) *web.Response {
	empresa, err := deRuta(r)
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, empresa.ID, true)
}

type DuenoNuevo struct {
	Name     string `json:"name"`
	Email    string `json:"email" transform:"lowercase"`
	Password string `json:"password"`
}

func (f *DuenoNuevo) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Name, rule.Required, rule.Max(255)).Label("nombre del dueño"),
		rule.Field(&f.Email, rule.Required, rule.Email, rule.Max(255), rule.Unique("users", "email")).
			Label("correo del dueño"),
		rule.Field(&f.Password, rule.Required, rule.Min(8)).Label("contraseña del dueño"),
	)
}

type PeriodoForm struct {
	Meses       *int     `json:"meses"`
	Monto       *float64 `json:"monto"`
	Observacion *string  `json:"observacion"`
}

func (f *PeriodoForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Meses, rule.Required, rule.Min(1), rule.Max(36)).Label("meses"),
		rule.Field(&f.Monto, rule.Required, rule.Min(0.0), rule.Max(99999999.0)).Label("monto"),
		rule.Field(&f.Observacion, rule.Max(255)).Label("observación"),
	)
}

const telefonoValido = `^[0-9 +()-]+$`

type NuevaForm struct {
	Nombre      string                       `json:"nombre"`
	Ruc         *string                      `json:"ruc"`
	Telefono    *string                      `json:"telefono"`
	Direccion   *string                      `json:"direccion"`
	Plan        validation.Sometimes[string] `json:"plan"`
	Dueno       DuenoNuevo                   `json:"dueno"`
	Suscripcion PeriodoForm                  `json:"suscripcion"`
}

func (f *NuevaForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Nombre, rule.Required, rule.Max(150)).Label("nombre"),
		rule.Field(&f.Ruc, rule.Digits(11), rule.Unique("empresas", "ruc")).Label("RUC"),
		rule.Field(&f.Telefono, rule.Max(20), rule.Regex(telefonoValido)).Label("teléfono"),
		rule.Field(&f.Direccion, rule.Max(255)).Label("dirección"),
		rule.Field(&f.Plan, rule.Required, rule.In(planes.Codigos...)).Label("plan"),
		rule.Field(&f.Dueno, rule.Required).Label("dueno"),
		rule.Field(&f.Suscripcion, rule.Required).Label("suscripcion"),
	)
}

// Store registra la bodega con su dueño y su primer periodo: todo o nada.
func Store(r *web.Request) *web.Response {
	form, err := r.Validate[NuevaForm]()
	if err != nil {
		return web.Fail(err)
	}
	clave, err := hash.Make(r, form.Dueno.Password)
	if err != nil {
		return web.Fail(err)
	}
	empresa := models.Empresa{
		Nombre: form.Nombre, Ruc: form.Ruc, Telefono: form.Telefono, Direccion: form.Direccion,
		Plan: planes.Predeterminado, Estado: models.EmpresaActiva,
	}
	if form.Plan.Present {
		empresa.Plan = form.Plan.Value
	}
	err = db.Transaction(r, func(ctx context.Context) error {
		if err := model.Create(ctx, &empresa); err != nil {
			return err
		}
		activo := true
		if err := model.Create(ctx, &models.User{
			Name: form.Dueno.Name, Email: form.Dueno.Email, Password: clave,
			Rol: models.Dueno, Activo: &activo, EmpresaID: &empresa.ID,
		}); err != nil {
			return err
		}
		_, err := renovar(ctx, empresa.ID, &form.Suscripcion)

		return err
	})
	if db.IsUniqueViolation(err) {
		return web.Invalid("dueno.email", "El correo del dueño ya está registrado.")
	}
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, empresa.ID, false).WithStatus(http.StatusCreated)
}

type DuenoCambio struct {
	Name     string  `json:"name"`
	Email    string  `json:"email" transform:"lowercase"`
	Password *string `json:"password"`
}

func (f *DuenoCambio) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Name, rule.Required, rule.Max(255)).Label("nombre del dueño"),
		rule.Field(&f.Email, rule.Required, rule.Email, rule.Max(255)).Label("correo del dueño"),
		// Sin contraseña nueva, la que tiene se queda.
		rule.Field(&f.Password, rule.Min(8)).Label("contraseña del dueño"),
	)
}

// Lo que no llega se queda como estaba.
type CambioForm struct {
	Nombre    string                        `json:"nombre"`
	Ruc       validation.Sometimes[*string] `json:"ruc"`
	Telefono  validation.Sometimes[*string] `json:"telefono"`
	Direccion validation.Sometimes[*string] `json:"direccion"`
	Plan      validation.Sometimes[string]  `json:"plan"`
	Dueno     *DuenoCambio                  `json:"dueno"`

	empresa int64
}

func (f *CambioForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Nombre, rule.Required, rule.Max(150)).Label("nombre"),
		rule.Field(&f.Ruc, rule.Digits(11), rule.Unique("empresas", "ruc").Ignore(f.empresa)).Label("RUC"),
		rule.Field(&f.Telefono, rule.Max(20), rule.Regex(telefonoValido)).Label("teléfono"),
		rule.Field(&f.Direccion, rule.Max(255)).Label("dirección"),
		rule.Field(&f.Plan, rule.Required, rule.In(planes.Codigos...)).Label("plan"),
	)
}

func Update(r *web.Request) *web.Response {
	empresa, err := deRuta(r)
	if err != nil {
		return web.Fail(err)
	}
	form := CambioForm{empresa: empresa.ID}
	if err := r.ValidateInto(&form); err != nil {
		return web.Fail(err)
	}
	var duenoID int64
	duenos, err := model.Query[models.User]().WhereEq("empresa_id", empresa.ID).WhereEq("rol", models.Dueno).
		OrderBy("id").Limit(1).Get(r)
	if err != nil {
		return web.Fail(err)
	}
	if len(duenos) > 0 {
		duenoID = duenos[0].ID
	}

	var delDueno db.Values
	if form.Dueno != nil && duenoID != 0 {
		ocupado, err := model.Query[models.User]().WhereEq("email", form.Dueno.Email).Where("id", "<>", duenoID).Exists(r)
		if err != nil {
			return web.Fail(err)
		}
		if ocupado {
			return web.Invalid("dueno.email", "El correo del dueño ya está registrado.")
		}
		delDueno = db.Values{"name": form.Dueno.Name, "email": form.Dueno.Email}
		if form.Dueno.Password != nil && *form.Dueno.Password != "" {
			clave, err := hash.Make(r, *form.Dueno.Password)
			if err != nil {
				return web.Fail(err)
			}
			delDueno["password"] = clave
		}
	}

	cambios := db.Values{"nombre": form.Nombre}
	for columna, campo := range map[string]validation.Sometimes[*string]{
		"ruc": form.Ruc, "telefono": form.Telefono, "direccion": form.Direccion,
	} {
		if campo.Present {
			cambios[columna] = campo.Value
		}
	}
	if form.Plan.Present {
		cambios["plan"] = form.Plan.Value
	}

	err = db.Transaction(r, func(ctx context.Context) error {
		if _, err := model.Query[models.Empresa]().WhereEq("id", empresa.ID).Update(ctx, cambios); err != nil {
			return err
		}
		if delDueno == nil {
			return nil
		}
		_, err := model.Query[models.User]().WhereEq("id", duenoID).Update(ctx, delDueno)

		return err
	})
	if err != nil {
		return web.Fail(err)
	}

	return responder(r, empresa.ID, false)
}

type EstadoForm struct {
	Estado string `json:"estado"`
}

func (f *EstadoForm) Rules() validation.Rules {
	return validation.For(f,
		rule.Field(&f.Estado, rule.Required, rule.In(models.EmpresaActiva, models.EmpresaSuspendida)).Label("estado"),
	)
}

func Estado(r *web.Request) *web.Response {
	empresa, err := deRuta(r)
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[EstadoForm]()
	if err != nil {
		return web.Fail(err)
	}
	if _, err := model.Query[models.Empresa]().WhereEq("id", empresa.ID).
		Update(r, db.Values{"estado": form.Estado}); err != nil {
		return web.Fail(err)
	}
	avisos.Empresa(r, empresa.ID, form.Estado)

	return responder(r, empresa.ID, false)
}

func presentarPeriodo(s models.Suscripcion) periodo {
	monto, _ := strconv.ParseFloat(s.Monto.String(), 64)
	p := periodo{
		ID: s.ID, FechaInicio: s.FechaInicio.String(), FechaFin: s.FechaFin.String(), Monto: monto,
		Observacion: s.Observacion,
	}
	if s.CreatedAt != nil {
		registrada := s.CreatedAt.Format(iso)
		p.RegistradaEl = &registrada
	}

	return p
}

// Suscripciones es el historial de alquiler, del más nuevo al más antiguo.
func Suscripciones(r *web.Request) *web.Response {
	empresa, err := deRuta(r)
	if err != nil {
		return web.Fail(err)
	}
	periodos, err := model.Query[models.Suscripcion]().WhereEq("empresa_id", empresa.ID).
		OrderByDesc("fecha_fin").Get(r)
	if err != nil {
		return web.Fail(err)
	}
	lista := []periodo{}
	for _, s := range periodos {
		lista = append(lista, presentarPeriodo(s))
	}

	return respuesta.Data(lista)
}

// Renovar añade un periodo a continuación del último, o desde hoy si ya venció.
func Renovar(r *web.Request) *web.Response {
	empresa, err := deRuta(r)
	if err != nil {
		return web.Fail(err)
	}
	form, err := r.Validate[PeriodoForm]()
	if err != nil {
		return web.Fail(err)
	}
	var nuevo *models.Suscripcion
	err = db.TransactionWithAttempts(r, 3, func(ctx context.Context) error {
		// Dos renovaciones a la vez no deben superponer periodos.
		if _, err := model.Query[models.Empresa]().LockForUpdate().Find(ctx, empresa.ID); err != nil {
			return err
		}
		var err error
		nuevo, err = renovar(ctx, empresa.ID, &form)

		return err
	})
	if err != nil {
		return web.Fail(err)
	}

	avisos.Empresa(r, empresa.ID, empresa.Estado)

	return respuesta.Data(presentarPeriodo(*nuevo)).WithStatus(http.StatusCreated)
}

func renovar(ctx context.Context, empresaID int64, form *PeriodoForm) (*models.Suscripcion, error) {
	inicio := date.Today(ctx)
	ultimos, err := model.Query[models.Suscripcion]().WhereEq("empresa_id", empresaID).
		OrderByDesc("fecha_fin").Limit(1).Get(ctx)
	if err != nil {
		return nil, err
	}
	if len(ultimos) > 0 && !ultimos[0].FechaFin.Before(inicio) {
		inicio = ultimos[0].FechaFin.AddDays(1)
	}
	s := &models.Suscripcion{
		EmpresaID: empresaID, FechaInicio: inicio, FechaFin: inicio.AddMonths(*form.Meses).AddDays(-1),
		Monto:       numeric.MustParse(strconv.FormatFloat(*form.Monto, 'f', 2, 64)),
		Observacion: form.Observacion,
	}

	return s, model.Create(ctx, s)
}
