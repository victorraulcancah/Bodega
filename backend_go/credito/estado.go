package credito

import (
	"cmp"
	"context"
	"go.laravel.com/date"
	"slices"

	"go.laravel.com/db"
	"go.laravel.com/model"

	"app/caja"
	"app/falla"
	"app/inquilino"
	"app/inventario"
	"app/mediospago"
	"app/models"
	"app/respuesta"
)

type Cliente struct {
	ID            int64    `json:"id"`
	Nombre        string   `json:"nombre"`
	Documento     *string  `json:"documento"`
	Telefono      *string  `json:"telefono"`
	LimiteCredito *float64 `json:"limite_credito"`
}

type Fila struct {
	Fecha    string  `json:"fecha"`
	Concepto string  `json:"concepto"`
	Cargo    float64 `json:"cargo"`
	Abono    float64 `json:"abono"`
	Saldo    float64 `json:"saldo"`
	orden    int
}

// Estado es la cuenta de un cliente.
type Estado struct {
	Cliente Cliente `json:"cliente"`
	Deuda   float64 `json:"deuda"`
	AFavor  float64 `json:"a_favor"`
	// Cuánto más se le puede fiar; nulo si no tiene tope.
	Disponible  *float64 `json:"disponible"`
	Movimientos []Fila   `json:"movimientos"`
}

// De arma el estado de cuenta: lo fiado, lo cobrado y los anticipos.
func De(ctx context.Context, c *models.Contacto) (*Estado, error) {
	ventas, err := inquilino.Consulta[models.Venta](ctx).
		WhereEq("medio_pago_tipo", models.Credito).WhereNull("anulada_el").WhereEq("cliente_id", c.ID).
		With("abonos").OrderBy("id").Get(ctx)
	if err != nil {
		return nil, err
	}
	anticipos, err := inquilino.Consulta[models.Anticipo](ctx).WhereEq("cliente_id", c.ID).OrderBy("id").Get(ctx)
	if err != nil {
		return nil, err
	}

	filas := []Fila{}
	deuda := 0.0
	for _, v := range ventas {
		numero := v.NumeroCompleto()
		filas = append(filas, Fila{Fecha: v.Fecha.Format(respuesta.FechaHora), Concepto: "Fiado " + numero, Cargo: v.Total})
		// Lo que salió de un anticipo ya está anotado cuando lo dejó.
		for _, a := range v.Abonos {
			if !a.DeAnticipo {
				filas = append(filas, Fila{
					Fecha: a.Fecha.Format(respuesta.FechaHora), orden: 1,
					Concepto: "Cobro " + numero + " (" + a.MedioPagoNombre + ")", Abono: a.Monto,
				})
			}
		}
		if pendiente := v.Total - v.Pagado(); v.Total > v.Pagado()+0.001 {
			deuda += pendiente
		}
	}
	for _, a := range anticipos {
		fila := Fila{Fecha: a.Fecha.Format(respuesta.FechaHora), orden: 1}
		if a.Monto > 0 {
			fila.Concepto, fila.Abono = "Anticipo ("+a.MedioPagoNombre+")", a.Monto
		} else {
			fila.Concepto, fila.Cargo = "Devolución ("+a.MedioPagoNombre+")", -a.Monto
		}
		filas = append(filas, fila)
	}
	slices.SortStableFunc(filas, func(a, b Fila) int {
		return cmp.Or(cmp.Compare(a.Fecha, b.Fecha), cmp.Compare(a.orden, b.orden))
	})
	saldo := 0.0
	for i := range filas {
		saldo = inventario.Redondear(saldo+filas[i].Cargo-filas[i].Abono, 2)
		filas[i].Saldo = saldo
	}

	aFavor, err := AFavor(ctx, c.ID, false)
	if err != nil {
		return nil, err
	}
	estado := &Estado{
		Cliente: Cliente{c.ID, c.Nombre, c.Documento, c.Telefono, c.LimiteCredito},
		Deuda:   inventario.Redondear(deuda, 2), AFavor: max(aFavor, 0), Movimientos: filas,
	}
	if c.LimiteCredito != nil {
		disponible := max(inventario.Redondear(*c.LimiteCredito-estado.Deuda+estado.AFavor, 2), 0)
		estado.Disponible = &disponible
	}

	return estado, nil
}

// FijarLinea pone o quita el tope de lo que se le fía.
func FijarLinea(ctx context.Context, cliente *models.Contacto, limite *float64) error {
	if limite != nil {
		redondo := inventario.Redondear(*limite, 2)
		limite = &redondo
	}
	cliente.LimiteCredito = limite

	return model.Save(ctx, cliente)
}

// Dinero es lo que el cliente deja o lo que se le devuelve.
type Dinero struct {
	Monto       float64
	MedioPagoID int64
	// Al devolver en efectivo: si el dinero sale del cajón.
	DeCaja     bool
	Referencia string
}

func medioPara(ctx context.Context, usuario *models.User, id int64) (*models.MedioPago, error) {
	medio, err := mediospago.ParaCobrar(ctx, usuario, id)
	if err == nil && medio.Tipo == models.Credito {
		return nil, falla.Campo("medio_pago_id", "Elige con qué se paga: no puede ser fiado.")
	}

	return medio, err
}

func repetido(ctx context.Context, usuario *models.User, referencia string) (bool, error) {
	if referencia == "" {
		return false, nil
	}

	return inquilino.Consulta[models.Anticipo](ctx).WhereEq("empresa_id", *usuario.EmpresaID).
		WhereEq("referencia_externa", referencia).Exists(ctx)
}

func anotar(ctx context.Context, usuario *models.User, cliente int64, medio *models.MedioPago, monto float64, movimiento *int64, referencia string) error {
	anticipo := models.Anticipo{
		EmpresaID: *usuario.EmpresaID, ClienteID: cliente, Monto: monto,
		MedioPagoID: &medio.ID, MedioPagoNombre: medio.Nombre, MedioPagoTipo: medio.Tipo,
		CajaMovimientoID: movimiento, UsuarioID: &usuario.ID, Fecha: date.Now(ctx),
	}
	if referencia != "" {
		anticipo.ReferenciaExterna = &referencia
	}

	return model.Create(ctx, &anticipo)
}

// Anticipar recibe plata por adelantado y paga con ella lo que deba.
func Anticipar(ctx context.Context, usuario *models.User, cliente *models.Contacto, d Dinero) error {
	medio, err := medioPara(ctx, usuario, d.MedioPagoID)
	if err != nil {
		return err
	}

	return db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		turno, err := caja.TomarTurno(ctx, usuario)
		if err != nil {
			return err
		}
		if ya, err := repetido(ctx, usuario, d.Referencia); err != nil || ya {
			return err
		}

		monto := inventario.Redondear(d.Monto, 2)
		var movimiento *int64
		if medio.Tipo == models.Efectivo && turno != nil {
			m, err := caja.RegistrarAutomatico(ctx, usuario, turno, models.Ingreso, monto,
				inventario.Recortar("Anticipo de "+cliente.Nombre, 150))
			if err != nil {
				return err
			}
			movimiento = &m.ID
		}
		if err := anotar(ctx, usuario, cliente.ID, medio, monto, movimiento, d.Referencia); err != nil {
			return err
		}

		return Aplicar(ctx, usuario, cliente.ID)
	})
}

// Devolver le regresa lo que dejó y no gastó.
func Devolver(ctx context.Context, usuario *models.User, cliente *models.Contacto, d Dinero) error {
	medio, err := medioPara(ctx, usuario, d.MedioPagoID)
	if err != nil {
		return err
	}

	return db.TransactionWithAttempts(ctx, 3, func(ctx context.Context) error {
		turno, err := caja.TomarTurno(ctx, usuario)
		if err != nil {
			return err
		}
		if ya, err := repetido(ctx, usuario, d.Referencia); err != nil || ya {
			return err
		}

		monto := inventario.Redondear(d.Monto, 2)
		aFavor, err := AFavor(ctx, cliente.ID, true)
		if err != nil {
			return err
		}
		if monto > aFavor+0.001 {
			return falla.Campo("monto", "Solo tiene S/ "+inventario.Soles(max(aFavor, 0))+" a favor.")
		}

		var movimiento *int64
		if medio.Tipo == models.Efectivo && d.DeCaja {
			if turno == nil {
				return falla.Campo("de_caja", "La caja está cerrada: ábrela o indica que el dinero no salió de ella.")
			}
			m, err := caja.RegistrarAutomatico(ctx, usuario, turno, models.Egreso, monto,
				inventario.Recortar("Devolución a "+cliente.Nombre, 150))
			if err != nil {
				return err
			}
			movimiento = &m.ID
		}

		return anotar(ctx, usuario, cliente.ID, medio, -monto, movimiento, d.Referencia)
	})
}
