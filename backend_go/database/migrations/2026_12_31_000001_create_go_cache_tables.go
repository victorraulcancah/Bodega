package migrations

import (
	"context"

	"go.laravel.com/cache"
	"go.laravel.com/schema"
)

// En una base nueva ya las creó la primera migración de caché; en la que ya
// existe faltan.
func createGoCacheTables(ctx context.Context) error {
	existe, err := schema.HasTable(ctx, "go_cache")
	if err != nil || existe {
		return err
	}

	return cache.CreateTables(ctx)
}
