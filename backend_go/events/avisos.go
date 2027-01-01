// Package events son los avisos en vivo a los teléfonos de una bodega. Cada uno
// lleva solo lo necesario para refrescar: los datos se piden a la API, que
// revisa los permisos.
package events

import (
	"fmt"

	"go.laravel.com/broadcast"
)

// Cada bodega solo puede escuchar su canal.
func canal(empresa int64) []broadcast.Channel {
	return []broadcast.Channel{broadcast.Private(fmt.Sprintf("empresa.%d", empresa))}
}

// Stock es lo que quedó de un producto.
type Stock struct {
	ID    int64   `json:"id"`
	Stock float64 `json:"stock"`
}

// StockActualizado lleva la lista vacía cuando hay que volver a pedir todo.
type StockActualizado struct {
	EmpresaID int64   `json:"-"`
	Productos []Stock `json:"productos"`
}

func (e StockActualizado) BroadcastOn() []broadcast.Channel { return canal(e.EmpresaID) }
func (StockActualizado) BroadcastAs() string                { return "stock.actualizado" }
func (StockActualizado) BroadcastNow() bool                 { return true }

// DatosActualizados dice en qué módulo cambió algo.
type DatosActualizados struct {
	EmpresaID int64  `json:"-"`
	Modulo    string `json:"modulo"`
}

func (e DatosActualizados) BroadcastOn() []broadcast.Channel { return canal(e.EmpresaID) }
func (DatosActualizados) BroadcastAs() string                { return "datos.actualizados" }
func (DatosActualizados) BroadcastNow() bool                 { return true }

// EmpresaActualizada avisa que la suspendieron, activaron o renovaron.
type EmpresaActualizada struct {
	ID     int64  `json:"id"`
	Estado string `json:"estado"`
}

func (e EmpresaActualizada) BroadcastOn() []broadcast.Channel { return canal(e.ID) }
func (EmpresaActualizada) BroadcastAs() string                { return "empresa.actualizada" }
func (EmpresaActualizada) BroadcastNow() bool                 { return true }

// ComprobanteActualizado avisa que SUNAT respondió por un comprobante.
type ComprobanteActualizado struct {
	EmpresaID      int64   `json:"-"`
	ID             int64   `json:"id"`
	Tipo           string  `json:"tipo"`
	NumeroCompleto string  `json:"numero_completo"`
	Total          float64 `json:"total"`
	Estado         string  `json:"estado"`
	Mensaje        *string `json:"mensaje"`
}

func (e ComprobanteActualizado) BroadcastOn() []broadcast.Channel { return canal(e.EmpresaID) }
func (ComprobanteActualizado) BroadcastAs() string                { return "comprobante.actualizado" }
func (ComprobanteActualizado) BroadcastNow() bool                 { return true }
