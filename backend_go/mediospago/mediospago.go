// Package mediospago son las formas de pago que acepta cada bodega.
package mediospago

import (
	"context"
	"database/sql"
	"errors"

	"go.laravel.com/model"

	"app/falla"
	"app/inquilino"
	"app/models"
)

// Con estos empieza cada bodega; luego puede crear los suyos.
var predeterminados = []struct{ nombre, tipo string }{
	{"Efectivo", models.Efectivo},
	{"Yape", models.Digital},
	{"Plin", models.Digital},
	{"Fiado", models.Credito},
}

// AsegurarPredeterminados crea los medios iniciales si la bodega no tiene.
func AsegurarPredeterminados(ctx context.Context, empresa int64) error {
	hay, err := de(ctx, empresa).Exists(ctx)
	if err != nil || hay {
		return err
	}
	for _, medio := range predeterminados {
		existe, err := de(ctx, empresa).WhereEq("nombre", medio.nombre).Exists(ctx)
		if err != nil {
			return err
		}
		if existe {
			continue
		}
		nuevo := models.MedioPago{EmpresaID: empresa, Nombre: medio.nombre, Tipo: medio.tipo, Activo: true}
		if err := model.Create(ctx, &nuevo); err != nil {
			return err
		}
	}

	return nil
}

// ParaCobrar es un medio activo de la bodega.
func ParaCobrar(ctx context.Context, usuario *models.User, id int64) (*models.MedioPago, error) {
	empresa := *usuario.EmpresaID
	if err := AsegurarPredeterminados(ctx, empresa); err != nil {
		return nil, err
	}
	medio, err := de(ctx, empresa).Find(ctx, id)
	if errors.Is(err, sql.ErrNoRows) || (err == nil && !medio.Activo) {
		return nil, falla.Campo("medio_pago_id", "Ese medio de pago no está disponible.")
	}

	return &medio, err
}

// Listar en el orden en que se crearon.
func Listar(ctx context.Context, empresa int64, soloActivos bool) ([]models.MedioPago, error) {
	if err := AsegurarPredeterminados(ctx, empresa); err != nil {
		return nil, err
	}

	consulta := de(ctx, empresa)
	if soloActivos {
		consulta = consulta.WhereEq("activo", true)
	}

	return consulta.OrderBy("id").Get(ctx)
}

// NombreLibre falla si la bodega ya usa ese nombre.
func NombreLibre(ctx context.Context, empresa int64, nombre string, excepto int64) error {
	existe, err := de(ctx, empresa).WhereEq("nombre", nombre).Where("id", "<>", excepto).Exists(ctx)
	if err != nil {
		return err
	}
	if existe {
		return falla.Campo("nombre", "Ya existe un medio de pago con ese nombre.")
	}

	return nil
}

// HayOtroEfectivo dice si queda con qué cobrar en la caja sin este medio.
func HayOtroEfectivo(ctx context.Context, medio *models.MedioPago) (bool, error) {
	return de(ctx, medio.EmpresaID).WhereEq("tipo", models.Efectivo).WhereEq("activo", true).
		Where("id", "<>", medio.ID).Exists(ctx)
}

// EnUso dice si ya se cobró o pagó con él.
func EnUso(ctx context.Context, id int64) (bool, error) {
	for _, consulta := range []func() (bool, error){
		func() (bool, error) {
			return inquilino.Consulta[models.Venta](ctx).WhereEq("medio_pago_id", id).Exists(ctx)
		},
		func() (bool, error) {
			return inquilino.Consulta[models.Abono](ctx).WhereEq("medio_pago_id", id).Exists(ctx)
		},
		func() (bool, error) {
			return inquilino.Consulta[models.Anticipo](ctx).WhereEq("medio_pago_id", id).Exists(ctx)
		},
	} {
		usado, err := consulta()
		if err != nil || usado {
			return usado, err
		}
	}

	return false, nil
}

func de(ctx context.Context, empresa int64) *model.Builder[models.MedioPago] {
	return inquilino.Consulta[models.MedioPago](ctx).WhereEq("empresa_id", empresa)
}
