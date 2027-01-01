// Package inquilino separa los datos de cada bodega. Las tablas con datos de
// una bodega se consultan y se crean solo por aquí.
package inquilino

import (
	"context"
	"database/sql"
	"errors"

	"go.laravel.com/auth"
	"go.laravel.com/model"
	"go.laravel.com/web"

	"app/falla"
	"app/models"
)

// Tabla es un modelo con columna empresa_id.
type Tabla interface{ DeEmpresa() }

// Consulta limita a la bodega del usuario que inició sesión. Sin sesión
// (consola) y para el superadministrador no filtra; un usuario sin bodega no
// ve nada.
func Consulta[T Tabla](ctx context.Context) *model.Builder[T] {
	consulta := model.Query[T]()

	usuario := auth.User[models.User](ctx)
	switch {
	case usuario == nil || usuario.EsSuperAdmin():
		return consulta
	case usuario.EmpresaID == nil:
		return consulta.WhereRaw("1 = 0")
	}

	return consulta.WhereEq("empresa_id", *usuario.EmpresaID)
}

// Empresa es la bodega con la que se guarda algo nuevo: sale de la sesión,
// nunca de lo que envíe el cliente.
func Empresa(ctx context.Context, indicada int64) int64 {
	usuario := auth.User[models.User](ctx)
	if usuario == nil || usuario.EsSuperAdmin() {
		return indicada
	}
	if usuario.EmpresaID == nil {
		return 0
	}

	return *usuario.EmpresaID
}

// DeRuta busca en la bodega el registro del parámetro de la ruta. El de otra
// bodega es como si no existiera.
func DeRuta[T Tabla](r *web.Request, parametro string, cargar ...string) (*T, error) {
	id, err := r.PathInt(parametro)
	if err != nil {
		return nil, falla.NoEncontrado()
	}

	return Buscar[T](r, id, cargar...)
}

// Buscar es el registro de la bodega con ese id.
func Buscar[T Tabla](ctx context.Context, id int64, cargar ...string) (*T, error) {
	consulta := Consulta[T](ctx)
	if len(cargar) > 0 {
		consulta = consulta.With(cargar...)
	}
	registro, err := consulta.Find(ctx, id)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, falla.NoEncontrado()
	}

	return &registro, err
}
