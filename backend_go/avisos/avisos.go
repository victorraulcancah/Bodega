// Package avisos manda a los teléfonos de una bodega lo que acaba de cambiar.
// Se llama con todo ya guardado, y un aviso que no sale no deshace nada.
package avisos

import (
	"cmp"
	"context"
	"log/slog"
	"maps"
	"net/http"
	"slices"
	"strings"

	"go.laravel.com/event"
	"go.laravel.com/web"

	"app/events"
	"app/facturacion"
	"app/memoria"
	"app/models"
)

// Con compras muy largas se avisa solo que hay que volver a consultar.
const maximoProductos = 50

func emitir(ctx context.Context, aviso any) {
	// Normalmente: el servidor de tiempo real está apagado.
	if err := event.Dispatch(ctx, aviso); err != nil {
		slog.WarnContext(ctx, "No se pudo enviar el aviso en vivo", "error", err)
	}
}

// Stock avisa cuánto quedó de cada producto; sin ninguno, que se pida todo.
func Stock(ctx context.Context, empresa int64, productos ...*models.Producto) {
	lista := []events.Stock{}
	if len(productos) <= maximoProductos {
		for _, p := range productos {
			lista = append(lista, events.Stock{ID: p.ID, Stock: p.Stock})
		}
	}
	emitir(ctx, events.StockActualizado{EmpresaID: empresa, Productos: lista})
}

// StockDe es Stock para los productos que tocó una operación; si no tocó
// ninguno, no avisa.
func StockDe(ctx context.Context, empresa int64, tocados map[int64]*models.Producto) {
	if len(tocados) == 0 {
		return
	}
	Stock(ctx, empresa, slices.SortedFunc(maps.Values(tocados), func(a, b *models.Producto) int {
		return cmp.Compare(a.ID, b.ID)
	})...)
}

// Datos avisa que algo cambió en un módulo.
func Datos(ctx context.Context, empresa int64, modulo string) {
	emitir(ctx, events.DatosActualizados{EmpresaID: empresa, Modulo: modulo})
}

// Empresa avisa el estado de la bodega.
func Empresa(ctx context.Context, id int64, estado string) {
	emitir(ctx, events.EmpresaActualizada{ID: id, Estado: estado})
}

// Comprobante avisa cómo le fue con SUNAT.
func Comprobante(ctx context.Context, c *models.Comprobante) {
	emitir(ctx, events.ComprobanteActualizado{
		EmpresaID: c.EmpresaID, ID: c.ID, Tipo: facturacion.ClaveDeTipo[c.TipoDoc],
		NumeroCompleto: c.NumeroCompleto(), Total: c.Total, Estado: c.Estado, Mensaje: c.SunatMensaje,
	})
}

// Cambios avisa cuando una petición guarda, cambia o borra algo de una bodega.
// Vale para todos los módulos, también los que se agreguen.
func Cambios(r *web.Request, next web.Next) *web.Response {
	res := next(r)
	if r.Method == http.MethodGet || r.Method == http.MethodHead || r.Method == http.MethodOptions ||
		res.Status >= http.StatusMultipleChoices {
		return res
	}

	// api/{modulo}/...
	partes := strings.Split(strings.Trim(r.URL.Path, "/"), "/")
	// Cotizar solo calcula, y lo de auth y el permiso del canal son de la sesión
	// de cada uno.
	if len(partes) < 2 || partes[1] == "auth" || partes[1] == "admin" || partes[1] == "broadcasting" ||
		partes[len(partes)-1] == "cotizar" {
		return res
	}
	usuario := models.CurrentUser(r)
	if usuario == nil || usuario.EmpresaID == nil {
		return res
	}

	// Después de responder, para no hacer esperar a quien guardó.
	ctx, empresa, modulo := context.WithoutCancel(r), *usuario.EmpresaID, partes[1]
	// Antes de responder: quien vuelva a pedir ya no recibe lo guardado.
	memoria.Cambio(ctx, empresa)
	r.AfterResponse(func() { Datos(ctx, empresa, modulo) })

	return res
}
