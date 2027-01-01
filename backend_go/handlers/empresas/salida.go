// Package empresas es el panel del proveedor: las bodegas y sus alquileres.
package empresas

import (
	"context"
	"time"

	"go.laravel.com/date"
	"go.laravel.com/model"

	"app/models"
	"app/plan"
	"app/planes"
)

const iso = "2006-01-02T15:04:05-07:00"

type dueno struct {
	ID    int64  `json:"id"`
	Name  string `json:"name"`
	Email string `json:"email"`
}

type salida struct {
	ID            int64         `json:"id"`
	Nombre        string        `json:"nombre"`
	Ruc           *string       `json:"ruc"`
	Telefono      *string       `json:"telefono"`
	Direccion     *string       `json:"direccion"`
	Plan          string        `json:"plan"`
	PlanNombre    string        `json:"plan_nombre"`
	UsoPlan       *plan.Resumen `json:"uso_plan,omitzero"`
	Estado        string        `json:"estado"`
	Situacion     string        `json:"situacion"`
	VenceEl       *string       `json:"vence_el"`
	DiasRestantes *int          `json:"dias_restantes"`
	Dueno         *dueno        `json:"dueno"`
	CreadaEl      *string       `json:"creada_el"`
}

// presentar carga de una vez los dueños y los periodos de esas empresas.
func presentar(ctx context.Context, empresas []models.Empresa) ([]salida, error) {
	lista := []salida{}
	if len(empresas) == 0 {
		return lista, nil
	}
	ids := make([]int64, len(empresas))
	for i, e := range empresas {
		ids[i] = e.ID
	}
	duenos, err := model.Query[models.User]().WhereIn("empresa_id", ids).WhereEq("rol", models.Dueno).
		OrderByDesc("id").Get(ctx)
	if err != nil {
		return nil, err
	}
	duenoDe := map[int64]*dueno{}
	for _, u := range duenos {
		duenoDe[*u.EmpresaID] = &dueno{u.ID, u.Name, u.Email}
	}
	periodos, err := model.Query[models.Suscripcion]().WhereIn("empresa_id", ids).Get(ctx)
	if err != nil {
		return nil, err
	}
	hoy := date.Today(ctx)
	vence := map[int64]date.Date{}
	alDia := map[int64]bool{}
	for _, s := range periodos {
		if actual, hay := vence[s.EmpresaID]; !hay || s.FechaFin.After(actual) {
			vence[s.EmpresaID] = s.FechaFin
		}
		if !s.FechaInicio.After(hoy) && !s.FechaFin.Before(hoy) {
			alDia[s.EmpresaID] = true
		}
	}

	for _, e := range empresas {
		s := salida{
			ID: e.ID, Nombre: e.Nombre, Ruc: e.Ruc, Telefono: e.Telefono, Direccion: e.Direccion, Plan: e.Plan,
			PlanNombre: planes.De(e.Plan).Nombre, Estado: e.Estado, Dueno: duenoDe[e.ID],
		}
		dias := 0
		if fin, hay := vence[e.ID]; hay {
			texto := fin.String()
			dias = diasEntre(hoy, fin)
			s.VenceEl, s.DiasRestantes = &texto, &dias
		}
		switch {
		case e.Estado == models.EmpresaSuspendida:
			s.Situacion = "suspendida"
		case !alDia[e.ID]:
			s.Situacion = "vencida"
		case dias <= models.DiasAviso:
			s.Situacion = "por_vencer"
		default:
			s.Situacion = "vigente"
		}
		if e.CreatedAt != nil {
			creada := e.CreatedAt.Format(iso)
			s.CreadaEl = &creada
		}
		lista = append(lista, s)
	}

	return lista, nil
}

// Días de calendario de una fecha a otra (negativo si ya pasó).
func diasEntre(desde, hasta date.Date) int {
	a, _ := time.Parse(time.DateOnly, desde.String())
	b, _ := time.Parse(time.DateOnly, hasta.String())

	return int(b.Sub(a).Hours() / 24)
}

type periodo struct {
	ID           int64   `json:"id"`
	FechaInicio  string  `json:"fecha_inicio"`
	FechaFin     string  `json:"fecha_fin"`
	Monto        float64 `json:"monto"`
	Observacion  *string `json:"observacion"`
	RegistradaEl *string `json:"registrada_el"`
}
