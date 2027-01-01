package tests

import (
	"cmp"
	"fmt"
	"os"
	"testing"
	"time"

	"go.laravel.com/laraveltest"

	"app/bootstrap"
)

func New(t testing.TB, with ...laraveltest.Option) *laraveltest.Client {
	with = append([]laraveltest.Option{
		laraveltest.Env(map[string]string{
			"APP_ENV":         "testing",
			"APP_LOCALE":      "es",
			"JWT_SECRET":      "secreto-solo-para-pruebas-0123456789",
			"JWT_TTL":         "60",
			"JWT_REFRESH_TTL": "20160",
			// En memoria, salvo que se pida probar contra MySQL.
			"DATABASE_URL":         cmp.Or(os.Getenv("TEST_DATABASE_URL"), "sqlite::memory:"),
			"APP_DEBUG":            "true",
			"BCRYPT_ROUNDS":        "4",
			"BROADCAST_CONNECTION": "discard",
			// Para probar contra Redis: TEST_CACHE_STORE=redis. Cada prueba con sus claves.
			"CACHE_STORE":       cmp.Or(os.Getenv("TEST_CACHE_STORE"), "database"),
			"CACHE_PREFIX":      fmt.Sprintf("prueba%d_", time.Now().UnixNano()),
			"FEATURE_STORE":     "memory",
			"INERTIA_SSR":       "false",
			"MAIL_MAILER":       "log",
			"OTEL_SDK_DISABLED": "true",
			"QUEUE_CONNECTION":  "sync",
			"SEARCH_ENGINE":     "database",
			"SESSION_DRIVER":    "memory",
			"SMS_SENDER":        "log",
			"WORKFLOW_STORE":    "memory",
		}),
		laraveltest.RefreshDatabase,
	}, with...)

	return laraveltest.New(t, bootstrap.Options(), with...)
}
