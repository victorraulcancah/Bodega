package comprobantes

import (
	"context"
	"fmt"
	"slices"
	"strings"
	"time"

	"go.laravel.com/crypt"
	"go.laravel.com/date"
	"go.laravel.com/db"
	"go.laravel.com/model"

	"app/facturacion"
	"app/falla"
	"app/inquilino"
	"app/models"
)

// Datos es lo que el dueño guarda de SUNAT. Usuario, clave y certificado vacíos
// dejan los que había.
type Datos struct {
	RUC             string
	RazonSocial     string
	NombreComercial *string // nil si no se envió
	BorrarNombre    bool    // se envió vacío
	Direccion       string
	Lugar           facturacion.Ubigeo
	UsuarioSol      string
	ClaveSol        string
	Certificado     string
	Entorno         string
}

// Configuracion es la de la bodega, o nil si todavía no la llenó.
func Configuracion(ctx context.Context, empresa int64) (*models.ConfiguracionSunat, error) {
	return configuracion(ctx, empresa)
}

// GuardarConfiguracion deja los datos y crea las series que falten. Devuelve los
// avisos que no impiden guardar.
func GuardarConfiguracion(ctx context.Context, empresa *models.Empresa, d Datos) (*models.ConfiguracionSunat, []string, error) {
	ruc, err := resolverRUC(ctx, empresa, d.RUC)
	if err != nil {
		return nil, nil, err
	}
	config, err := configuracion(ctx, empresa.ID)
	if err != nil {
		return nil, nil, err
	}
	if config == nil {
		config = &models.ConfiguracionSunat{EmpresaID: empresa.ID}
	}
	config.RazonSocial, config.Direccion, config.Entorno = d.RazonSocial, d.Direccion, d.Entorno
	config.Ubigeo, config.Departamento, config.Provincia, config.Distrito =
		d.Lugar.Codigo, d.Lugar.Departamento, d.Lugar.Provincia, d.Lugar.Distrito
	if d.NombreComercial != nil {
		config.NombreComercial = d.NombreComercial
	} else if d.BorrarNombre {
		config.NombreComercial = nil
	}
	if d.UsuarioSol != "" {
		config.UsuarioSol = crypt.NewEncrypted(d.UsuarioSol)
	}
	if d.ClaveSol != "" {
		config.ClaveSol = crypt.NewEncrypted(d.ClaveSol)
	}
	avisos := []string{}
	if d.Certificado != "" {
		pem := strings.TrimSpace(d.Certificado) + "\n"
		datos, err := facturacion.Inspeccionar(pem)
		if err != nil {
			return nil, nil, falla.Campo("certificado", err.Error())
		}
		if datos.Vence.Before(date.Now(ctx)) {
			return nil, nil, falla.Campo("certificado", "El certificado venció el "+datos.Vence.Format(time.DateOnly)+".")
		}
		vence, err := date.Parse(datos.Vence.Format(time.DateOnly))
		if err != nil {
			return nil, nil, err
		}
		config.Certificado = crypt.NewEncrypted(pem)
		config.CertificadoTitular, config.CertificadoVence, config.CertificadoHuella = datos.Titular, vence, datos.Huella
		if len(datos.RUCs) > 0 && !slices.Contains(datos.RUCs, ruc) {
			avisos = append(avisos, "El certificado pertenece al RUC "+strings.Join(datos.RUCs, ", ")+
				" y no al RUC "+ruc+". SUNAT rechazará los comprobantes salvo que ese RUC esté autorizado a firmar por usted.")
		}
	}

	err = db.Transaction(ctx, func(ctx context.Context) error {
		if texto(empresa.Ruc) != ruc {
			empresa.Ruc = &ruc
			if err := model.Save(ctx, empresa); err != nil {
				return err
			}
		}
		if err := guardar(ctx, config, config.ID); err != nil {
			return err
		}

		return seriesPredeterminadas(ctx, empresa.ID, config.Entorno)
	})

	return config, avisos, err
}

func resolverRUC(ctx context.Context, empresa *models.Empresa, ruc string) (string, error) {
	if empresa.Ruc != nil {
		if ruc != "" && ruc != *empresa.Ruc {
			return "", falla.Campo("ruc", "El RUC no coincide con el de tu empresa. Pide al administrador que lo corrija.")
		}

		return *empresa.Ruc, nil
	}
	if ruc == "" {
		return "", falla.Campo("ruc", "El campo RUC es obligatorio.")
	}
	usado, err := model.Query[models.Empresa]().WhereEq("ruc", ruc).Where("id", "<>", empresa.ID).Exists(ctx)
	if err != nil {
		return "", err
	}
	if usado {
		return "", falla.Campo("ruc", "El RUC ya está registrado.")
	}

	return ruc, nil
}

func deLaBodega(empresa int64, entorno string) *model.Builder[models.Serie] {
	return model.Query[models.Serie]().WhereEq("empresa_id", empresa).WhereEq("entorno", entorno)
}

func seriesPredeterminadas(ctx context.Context, empresa int64, entorno string) error {
	for _, s := range facturacion.SeriesPredeterminadas {
		existe, err := deLaBodega(empresa, entorno).WhereEq("serie", s.Serie).Exists(ctx)
		if err != nil {
			return err
		}
		if existe {
			continue
		}
		if err := model.Create(ctx, &models.Serie{
			EmpresaID: empresa, Entorno: entorno, TipoDoc: s.Tipo, Serie: s.Serie,
		}); err != nil {
			return err
		}
	}

	return nil
}

func entornoDe(ctx context.Context, empresa int64) (string, error) {
	config, err := configuracion(ctx, empresa)
	if err != nil {
		return "", err
	}
	if config == nil {
		return "", falla.Campo("configuracion", "Primero configura tus datos de SUNAT.")
	}

	return config.Entorno, nil
}

// Series son las del entorno en el que está la bodega.
func Series(ctx context.Context, empresa int64) ([]models.Serie, error) {
	entorno, err := entornoDe(ctx, empresa)
	if err != nil {
		return nil, err
	}

	return deLaBodega(empresa, entorno).OrderBy("tipo_doc").OrderBy("id").Get(ctx)
}

// GuardarSerie fija por qué número va una serie.
func GuardarSerie(ctx context.Context, empresa int64, tipo, serie string, ultimo int64) (*models.Serie, error) {
	entorno, err := entornoDe(ctx, empresa)
	if err != nil {
		return nil, err
	}
	fila, err := oNada(deLaBodega(empresa, entorno).WhereEq("serie", serie).First(ctx))
	if err != nil {
		return nil, err
	}
	if fila != nil && fila.TipoDoc != tipo {
		return nil, falla.Campo("serie", "La serie "+serie+" ya se usa para otro tipo de comprobante.")
	}
	emitido, err := inquilino.Consulta[models.Comprobante](ctx).WhereEq("empresa_id", empresa).
		WhereEq("entorno", entorno).WhereEq("serie", serie).Max[*int64](ctx, "numero")
	if err != nil {
		return nil, err
	}
	if emitido != nil && ultimo < *emitido {
		return nil, falla.Campo("ultimo_numero", fmt.Sprintf("Ya se emitió el número %d: no se puede retroceder.", *emitido))
	}
	if fila == nil {
		fila = &models.Serie{EmpresaID: empresa, Entorno: entorno, Serie: serie}
	}
	fila.TipoDoc, fila.UltimoNumero = tipo, ultimo

	return fila, guardar(ctx, fila, fila.ID)
}

// guardar inserta lo nuevo y actualiza lo que ya estaba.
func guardar[T any](ctx context.Context, fila *T, id int64) error {
	if id == 0 {
		return model.Create(ctx, fila)
	}

	return model.Save(ctx, fila)
}
