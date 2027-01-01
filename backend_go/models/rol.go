package models

import (
	"time"

	"go.laravel.com/db"
	"go.laravel.com/model"
)

// RolBodega es un rol que cada bodega arma para sus empleados.
type RolBodega struct {
	model.Model

	ID        int64             `json:"id"`
	EmpresaID int64             `json:"empresa_id"`
	Nombre    string            `json:"nombre"`
	Permisos  db.JSON[[]string] `json:"permisos"`
	CreatedAt *time.Time        `json:"created_at"`
	UpdatedAt *time.Time        `json:"updated_at"`
}

func (RolBodega) TableName() string { return "roles" }

// DeEmpresa marca la tabla como de una bodega: ver el paquete inquilino.
func (RolBodega) DeEmpresa() {}
