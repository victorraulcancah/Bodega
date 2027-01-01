package bootstrap

import (
	"net/http"
	"time"
	_ "time/tzdata"

	laravel "go.laravel.com"
	"go.laravel.com/auth"
	"go.laravel.com/config"
	"go.laravel.com/db"
	"go.laravel.com/db/mysql"
	"go.laravel.com/db/sqlite"
	"go.laravel.com/inertia"
	"go.laravel.com/middleware"
	"go.laravel.com/web"

	"app/acceso"
	"app/commands"
	"app/database/migrations"
	"app/database/schema"
	"app/database/seeders"
	"app/falla"
	"app/jobs"
	"app/lang"
	"app/listeners"
	"app/models"
	"app/resources"
	"app/routes"
	"app/services"
)

// Las fechas se guardan y se muestran con la hora de Perú, como en Laravel.
func init() {
	lima, err := time.LoadLocation("America/Lima")
	if err != nil {
		panic(err)
	}
	time.Local = lima
}

func Options() laravel.Options {
	return laravel.Options{
		Routes: laravel.Routes{
			Web:    routes.Web,
			API:    routes.API,
			Health: "/up",
		},
		Middleware: func(m *laravel.Middleware, cfg *config.Config) {
			// En el servidor nginx está delante, en la misma máquina: de él se cree la
			// IP de cada teléfono y si entró por https.
			m.TrustedProxies = []string{"127.0.0.1"}
			m.TrustedHeaders = []string{"X-Forwarded-For", "X-Forwarded-Proto"}

			// El token ya va firmado: se lee tal cual, en las pantallas y en la API.
			m.Replace(middleware.EncryptCookies{Except: []string{acceso.Cookie}})

			m.Web.Append(auth.Session[models.User]{})

			m.Web.Append(inertia.Middleware{
				Share:     share,
				ErrorPage: "Error",
			})
		},
		Views:        resources.Views,
		Translations: lang.Files,
		Errors:       web.Errors{Respond: comoLaravel},

		// Tablas propias: la "cache" que ya existe tiene otro formato.
		Configure: func(cfg *config.Config, _ *config.Env) {
			cfg.Cache.Table, cfg.Cache.LockTable = "go_cache", "go_cache_locks"

			// Si el servidor de tiempo real no responde, no se debe demorar la venta.
			reverb := cfg.Broadcasting.Connections["reverb"]
			reverb.Timeout = 3 * time.Second
			cfg.Broadcasting.Connections["reverb"] = reverb
		},

		Drivers:    []db.Driver{mysql.Driver, sqlite.Driver},
		Migrations: migrations.All,
		Schema:     schema.Dumps,
		Seeders:    seeders.All,

		Commands:  commands.All,
		Schedule:  commands.Schedule,
		Listeners: listeners.All,
		Jobs:      jobs.All,

		Services: laravel.BuildServices(services.New),
	}
}

func share(r *web.Request) (inertia.Props, error) {
	return inertia.Props{
		"name":   config.From(r).App.Name,
		"status": r.Session().Get("status"),
	}, nil
}

// comoLaravel deja los mensajes de error iguales a los que la app ya conoce.
func comoLaravel(_ *web.Request, res *web.Response, err error) *web.Response {
	mensaje := map[int]string{
		http.StatusUnauthorized:    "Unauthenticated.",
		http.StatusTooManyRequests: "Too Many Attempts.",
	}[res.Status]
	if mensaje == "" || falla.Es(err) {
		return res
	}

	return res.WithBody(web.JSON(map[string]string{"message": mensaje}))
}
