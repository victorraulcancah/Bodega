package services

import (
	"context"
	"time"

	laravel "go.laravel.com"
	"go.laravel.com/config"

	"app/jwt"
)

type Services struct {
	Sesiones   jwt.Firmador
	SuperAdmin SuperAdmin
	Apisperu   Apisperu
	// Con esta clave entran el dueño y el vendedor de la bodega de prueba.
	DemoPassword string
}

// Apisperu es la consulta de RUC y DNI. La clave vive solo en el servidor.
type Apisperu struct{ URL, Token string }

// SuperAdmin es la cuenta que crea el seeder.
type SuperAdmin struct{ Nombre, Email, Password string }

func New(env *config.Env, app *laravel.App) Services {
	return Services{
		Sesiones: jwt.Firmador{
			Secreto:   env.String("JWT_SECRET", ""),
			Emisor:    env.String("APP_URL", ""),
			TTL:       time.Duration(env.Int("JWT_TTL", 60)) * time.Minute,
			Renovable: time.Duration(env.Int("JWT_REFRESH_TTL", 20160)) * time.Minute,
		},
		Apisperu: Apisperu{
			URL:   env.String("APISPERU_URL", "https://dniruc.apisperu.com/api/v1"),
			Token: env.String("APISPERU_TOKEN", ""),
		},
		DemoPassword: env.String("DEMO_PASSWORD", env.String("SUPERADMIN_PASSWORD", "")),
		SuperAdmin: SuperAdmin{
			Nombre:   env.String("SUPERADMIN_NAME", "Super Admin"),
			Email:    env.String("SUPERADMIN_EMAIL", ""),
			Password: env.String("SUPERADMIN_PASSWORD", ""),
		},
	}
}

func From(ctx context.Context) *Services {
	return laravel.ServicesOf[*Services](ctx)
}
