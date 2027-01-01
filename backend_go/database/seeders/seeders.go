package seeders

import (
	"context"
	"log/slog"
	"strings"

	laravel "go.laravel.com"
	"go.laravel.com/hash"
	"go.laravel.com/model"

	"app/models"
	"app/services"
)

var All = []laravel.Seeder{
	{Name: "database", Run: superAdmin, WithoutEvents: true},
	// Solo para desarrollar: db:seed demo
	{Name: "demo", Run: demo},
}

// Crea la cuenta del administrador; si ya existe, no la toca.
func superAdmin(ctx context.Context) error {
	cuenta := services.From(ctx).SuperAdmin
	email := strings.ToLower(cuenta.Email)
	if email == "" || cuenta.Password == "" {
		slog.WarnContext(ctx, "Define SUPERADMIN_EMAIL y SUPERADMIN_PASSWORD en el .env.")

		return nil
	}

	existe, err := model.Query[models.User]().WhereEq("email", email).Exists(ctx)
	if err != nil || existe {
		return err
	}
	clave, err := hash.Make(ctx, cuenta.Password)
	if err != nil {
		return err
	}
	activo := true

	return model.Create(ctx, &models.User{
		Name: cuenta.Nombre, Email: email, Password: clave, Rol: models.SuperAdmin, Activo: &activo,
	})
}
