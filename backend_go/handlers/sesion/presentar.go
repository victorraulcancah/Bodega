package sesion

import (
	"context"
	"time"

	"go.laravel.com/auth"
	"go.laravel.com/date"
	"go.laravel.com/model"

	"app/acceso"
	"app/models"
	"app/planes"
)

// Usuario es lo que la app y el panel saben de quien ingresó.
type Usuario struct {
	ID        int64  `json:"id"`
	Name      string `json:"name"`
	Email     string `json:"email"`
	Rol       string `json:"rol"`
	RolNombre string `json:"rol_nombre"`
	// Las pantallas y acciones que la app debe mostrarle.
	Permisos []string `json:"permisos"`
	// Las funciones extra del plan de su bodega: la app esconde lo que no trae.
	Funciones []string `json:"funciones"`
	Empresa   *Empresa `json:"empresa"`
}

type Empresa struct {
	ID            int64   `json:"id"`
	Nombre        string  `json:"nombre"`
	Ruc           *string `json:"ruc"`
	Telefono      *string `json:"telefono"`
	Direccion     *string `json:"direccion"`
	Plan          string  `json:"plan"`
	PlanNombre    string  `json:"plan_nombre"`
	Estado        string  `json:"estado"`
	Situacion     string  `json:"situacion"`
	VenceEl       *string `json:"vence_el"`
	DiasRestantes *int    `json:"dias_restantes"`
	Dueno         *Dueno  `json:"dueno"`
	CreadaEl      *string `json:"creada_el"`
}

type Dueno struct {
	ID    int64  `json:"id"`
	Name  string `json:"name"`
	Email string `json:"email"`
}

func presentar(ctx context.Context, u *models.User) (*Usuario, error) {
	permisos, err := acceso.Permisos(ctx, u)
	if err != nil {
		return nil, err
	}
	nombre, err := acceso.NombreDelRol(ctx, u)
	if err != nil {
		return nil, err
	}
	salida := &Usuario{
		ID: u.ID, Name: u.Name, Email: u.Email, Rol: u.Rol, RolNombre: nombre,
		Permisos: permisos, Funciones: []string{},
	}

	empresa, err := acceso.Empresa(ctx, u)
	if err != nil || empresa == nil {
		return salida, err
	}
	salida.Funciones = planes.De(empresa.Plan).Funciones
	salida.Empresa, err = presentarEmpresa(ctx, empresa)

	return salida, err
}

func presentarEmpresa(ctx context.Context, e *models.Empresa) (*Empresa, error) {
	salida := &Empresa{
		ID: e.ID, Nombre: e.Nombre, Ruc: e.Ruc, Telefono: e.Telefono, Direccion: e.Direccion,
		Plan: e.Plan, PlanNombre: planes.De(e.Plan).Nombre, Estado: e.Estado,
	}

	primero, err := model.Query[models.User]().WhereEq("empresa_id", e.ID).WhereEq("rol", models.Dueno).First(ctx)
	dueno, err := auth.Found(&primero, err)
	if err != nil {
		return nil, err
	}
	if dueno != nil {
		salida.Dueno = &Dueno{ID: dueno.ID, Name: dueno.Name, Email: dueno.Email}
	}

	alDia, err := acceso.AlDia(ctx, e.ID)
	if err != nil {
		return nil, err
	}

	reciente, err := model.Query[models.Suscripcion]().WhereEq("empresa_id", e.ID).Latest("fecha_fin").First(ctx)
	ultima, err := auth.Found(&reciente, err)
	if err != nil {
		return nil, err
	}
	if ultima != nil {
		fin, dias := ultima.FechaFin.String(), date.Today(ctx).DaysUntil(ultima.FechaFin)
		salida.VenceEl, salida.DiasRestantes = &fin, &dias
	}

	switch {
	case e.Estado == models.EmpresaSuspendida:
		salida.Situacion = "suspendida"
	case !alDia:
		salida.Situacion = "vencida"
	case salida.DiasRestantes != nil && *salida.DiasRestantes <= models.DiasAviso:
		salida.Situacion = "por_vencer"
	default:
		salida.Situacion = "vigente"
	}

	if e.CreatedAt != nil {
		creada := e.CreatedAt.In(time.Local).Format("2006-01-02T15:04:05-07:00")
		salida.CreadaEl = &creada
	}

	return salida, nil
}
