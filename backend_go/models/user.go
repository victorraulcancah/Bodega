package models

import (
	"context"
	"strconv"
	"time"

	"go.laravel.com/auth"
	"go.laravel.com/model"
)

// Quién es cada usuario.
const (
	SuperAdmin = "superadmin"
	Dueno      = "dueno"
	Vendedor   = "vendedor"
)

type User struct {
	model.Model

	ID              int64      `json:"id"`
	EmpresaID       *int64     `json:"empresa_id"`
	Name            string     `json:"name"`
	Email           string     `json:"email"`
	EmailVerifiedAt *time.Time `json:"-"`
	Password        string     `json:"-"`
	Rol             string     `json:"rol" db:",default"`
	RolID           *int64     `json:"rol_id"`
	// Puntero para poder guardar false: la columna arranca en true.
	Activo        *bool      `json:"activo" db:",default"`
	RememberToken *string    `json:"-"`
	CreatedAt     *time.Time `json:"created_at"`
	UpdatedAt     *time.Time `json:"updated_at"`
}

func (u User) AuthIdentifier() string { return strconv.FormatInt(u.ID, 10) }
func (u User) AuthPassword() string   { return u.Password }

func (u User) AuthRememberToken() string {
	if u.RememberToken == nil {
		return ""
	}

	return *u.RememberToken
}

func (u *User) EsSuperAdmin() bool { return u.Rol == SuperAdmin }
func (u *User) EsDueno() bool      { return u.Rol == Dueno }
func (u *User) EstaActivo() bool   { return u.Activo == nil || *u.Activo }

var _ auth.Authenticatable = User{}

func CurrentUser(ctx context.Context) *User {
	return auth.User[User](ctx)
}
