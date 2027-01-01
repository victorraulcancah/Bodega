// Package plan cuenta lo que cada bodega ha usado de su plan de alquiler.
package plan

import (
	"context"
	"fmt"
	"time"

	"go.laravel.com/db"

	"app/models"
	"app/planes"
)

const consultas = "consultas"

// Resumen es el plan de una bodega y lo que ha usado de él.
type Resumen struct {
	Codigo    string         `json:"codigo"`
	Nombre    string         `json:"nombre"`
	Precio    int            `json:"precio"`
	Funciones []string       `json:"funciones"`
	Limites   map[string]int `json:"limites"`
	Uso       map[string]int `json:"uso"`
}

// De arma el resumen del plan de la bodega.
func De(ctx context.Context, empresa *models.Empresa) (*Resumen, error) {
	p := planes.De(empresa.Plan)
	r := &Resumen{
		Codigo: planes.Codigo(empresa.Plan), Nombre: p.Nombre, Precio: p.Precio,
		Funciones: p.Funciones, Limites: p.Limites, Uso: map[string]int{},
	}
	for clave := range planes.Nombres {
		usado, err := usoDe(ctx, empresa.ID, clave)
		if err != nil {
			return nil, err
		}
		r.Uso[clave] = usado
	}

	return r, nil
}

// Tope es el aviso de que se llegó al límite, o "" si todavía hay lugar.
func Tope(ctx context.Context, empresa *models.Empresa, clave string) (string, error) {
	p := planes.De(empresa.Plan)
	limite := p.Limites[clave]
	usado, err := usoDe(ctx, empresa.ID, clave)
	if err != nil || usado < limite {
		return "", err
	}
	que := planes.Nombres[clave]

	switch clave {
	case "comprobantes_mes":
		return fmt.Sprintf("Llegaste al tope de %d %s de tu plan %s. "+
			"Se renueva el mes que viene; mientras tanto puedes seguir vendiendo con nota de venta.",
			limite, que, p.Nombre), nil
	case "consultas_mes":
		return fmt.Sprintf("Llegaste al tope de %d %s de tu plan %s. Escribe los datos a mano.",
			limite, que, p.Nombre), nil
	}

	return fmt.Sprintf("Tu plan %s permite hasta %d %s. Pide cambiar de plan para agregar más.",
		p.Nombre, limite, que), nil
}

// RegistrarConsulta suma una consulta de DNI o RUC en el mes.
func RegistrarConsulta(ctx context.Context, empresaID int64) error {
	ahora := time.Now()
	_, err := db.Table("usos_plan").UpsertSet(ctx,
		[]db.Values{{
			"empresa_id": empresaID, "clave": consultas, "periodo": ahora.Format("2006-01"),
			"cantidad": 1, "created_at": ahora, "updated_at": ahora,
		}},
		[]string{"empresa_id", "clave", "periodo"},
		db.Values{"cantidad": db.Raw("usos_plan.cantidad + 1"), "updated_at": ahora},
	)

	return err
}

func usoDe(ctx context.Context, empresaID int64, clave string) (int, error) {
	ahora := time.Now()
	switch clave {
	case "usuarios":
		return db.Table("users").WhereEq("empresa_id", empresaID).WhereEq("activo", true).Count(ctx)
	case "productos":
		return db.Table("productos").WhereEq("empresa_id", empresaID).WhereEq("activo", true).Count(ctx)
	case "comprobantes_mes":
		// Boletas y facturas en producción: las notas que corrigen no cuentan.
		inicio := time.Date(ahora.Year(), ahora.Month(), 1, 0, 0, 0, 0, ahora.Location())

		return db.Table("comprobantes").WhereEq("empresa_id", empresaID).WhereEq("entorno", "produccion").
			WhereNull("afectado_id").Where("created_at", ">=", inicio).Count(ctx)
	}

	filas, err := db.Table("usos_plan").Select("cantidad").
		WhereEq("empresa_id", empresaID).WhereEq("clave", consultas).WhereEq("periodo", ahora.Format("2006-01")).
		Get[struct{ Cantidad int }](ctx)
	if err != nil || len(filas) == 0 {
		return 0, err
	}

	return filas[0].Cantidad, nil
}
