package models

import (
	"time"

	"go.laravel.com/date"
	"go.laravel.com/model"
	"go.laravel.com/numeric"
)

const (
	EmpresaActiva     = "activa"
	EmpresaSuspendida = "suspendida"

	// DiasAviso antes del vencimiento, una empresa se marca "por vencer".
	DiasAviso = 7
)

type Empresa struct {
	model.Model

	ID        int64      `json:"id"`
	Nombre    string     `json:"nombre"`
	Ruc       *string    `json:"ruc"`
	Telefono  *string    `json:"telefono"`
	Direccion *string    `json:"direccion"`
	Plan      string     `json:"plan" db:",default"`
	Estado    string     `json:"estado" db:",default"`
	CreatedAt *time.Time `json:"created_at"`
	UpdatedAt *time.Time `json:"updated_at"`

	Suscripciones []Suscripcion `json:"-" model:"has_many"`
}

type Suscripcion struct {
	model.Model

	ID          int64           `json:"id"`
	EmpresaID   int64           `json:"empresa_id"`
	FechaInicio date.Date       `json:"fecha_inicio"`
	FechaFin    date.Date       `json:"fecha_fin"`
	Monto       numeric.Decimal `json:"monto"`
	Observacion *string         `json:"observacion"`
	CreatedAt   *time.Time      `json:"created_at"`
	UpdatedAt   *time.Time      `json:"updated_at"`
}

func (Suscripcion) TableName() string { return "suscripciones" }
