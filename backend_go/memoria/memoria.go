// Package memoria lleva la versión de los datos de cada bodega. Lo que se guarda
// en caché va atado a esa versión: al cambiar algo sube, y lo guardado antes ya
// no se vuelve a servir. Sirve igual con la base de datos que con Redis
// (CACHE_STORE).
package memoria

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"go.laravel.com/cache"
)

func clave(empresa int64) string { return fmt.Sprintf("version:%d", empresa) }

// Cambio se llama después de guardar algo de la bodega y antes de responder.
func Cambio(ctx context.Context, empresa int64) {
	if _, err := cache.IncrementOrAdd(ctx, clave(empresa), 1, 30*24*time.Hour); err != nil {
		slog.WarnContext(ctx, "no se pudo marcar el cambio en la caché", "empresa", empresa, "error", err)
	}
}

// Recordar devuelve lo guardado para la versión actual de la bodega, o lo calcula
// y lo guarda un rato.
func Recordar[T any](ctx context.Context, empresa int64, nombre string, calcular func(context.Context) (T, error)) (T, error) {
	version, _, err := cache.Get[int64](ctx, clave(empresa))
	if err != nil {
		var nada T

		return nada, err
	}

	return cache.Remember(ctx, fmt.Sprintf("%s:%d:%d", nombre, empresa, version), 10*time.Minute, calcular)
}
