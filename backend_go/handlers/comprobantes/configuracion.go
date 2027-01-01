package comprobantes

import (
	"io"
	"time"

	"go.laravel.com/date"
	"go.laravel.com/model"
	"go.laravel.com/validation"
	"go.laravel.com/validation/rule"
	"go.laravel.com/web"

	"app/comprobantes"
	"app/facturacion"
	"app/models"
	"app/respuesta"
)

type certificado struct {
	Titular      *string `json:"titular"`
	VigenteHasta string  `json:"vigente_hasta"`
	Vencido      bool    `json:"vencido"`
	Huella       string  `json:"huella_sha256"`
}

// La clave SOL y el certificado no se devuelven nunca.
type configuracion struct {
	RUC             *string     `json:"ruc"`
	RazonSocial     string      `json:"razon_social"`
	NombreComercial *string     `json:"nombre_comercial"`
	Direccion       string      `json:"direccion"`
	Ubigeo          string      `json:"ubigeo"`
	Departamento    string      `json:"departamento"`
	Provincia       string      `json:"provincia"`
	Distrito        string      `json:"distrito"`
	UsuarioSol      string      `json:"usuario_sol"`
	Entorno         string      `json:"entorno"`
	Certificado     certificado `json:"certificado"`
}

func presentar(r *web.Request, empresa *models.Empresa, c *models.ConfiguracionSunat) configuracion {
	return configuracion{
		RUC: empresa.Ruc, RazonSocial: c.RazonSocial, NombreComercial: c.NombreComercial, Direccion: c.Direccion,
		Ubigeo: c.Ubigeo, Departamento: c.Departamento, Provincia: c.Provincia, Distrito: c.Distrito,
		UsuarioSol: c.UsuarioSol.Value, Entorno: c.Entorno,
		Certificado: certificado{
			Titular: c.CertificadoTitular, VigenteHasta: c.CertificadoVence.String(),
			Vencido: c.CertificadoVence.Before(date.Today(r)), Huella: c.CertificadoHuella,
		},
	}
}

func empresaDe(r *web.Request) (*models.Empresa, error) {
	empresa, err := model.Query[models.Empresa]().Find(r, *models.CurrentUser(r).EmpresaID)

	return &empresa, err
}

// Configuracion muestra los datos de SUNAT, o null si no se han llenado.
func Configuracion(r *web.Request) *web.Response {
	empresa, err := empresaDe(r)
	if err != nil {
		return web.Fail(err)
	}
	c, err := comprobantes.Configuracion(r, empresa.ID)
	if err != nil {
		return web.Fail(err)
	}
	if c == nil {
		return respuesta.Data(nil)
	}

	return respuesta.Data(presentar(r, empresa, c))
}

type ConfiguracionForm struct {
	RUC             *string                       `json:"ruc"`
	RazonSocial     string                        `json:"razon_social"`
	NombreComercial validation.Sometimes[*string] `json:"nombre_comercial"`
	Direccion       string                        `json:"direccion"`
	Ubigeo          string                        `json:"ubigeo"`
	Departamento    *string                       `json:"departamento"`
	Provincia       *string                       `json:"provincia"`
	Distrito        *string                       `json:"distrito"`
	UsuarioSol      *string                       `json:"usuario_sol"`
	ClaveSol        *string                       `json:"clave_sol"`
	Certificado     *web.Upload                   `json:"certificado"`
	Entorno         string                        `json:"entorno"`
}

func (f *ConfiguracionForm) Rules(r *web.Request) (validation.Rules, error) {
	// La primera vez todo es obligatorio; después las credenciales y el
	// certificado solo se envían si cambian.
	actual, err := comprobantes.Configuracion(r, *models.CurrentUser(r).EmpresaID)
	if err != nil {
		return validation.Rules{}, err
	}
	nueva := actual == nil
	_, conocido := facturacion.LugarDe(f.Ubigeo)

	return validation.For(f,
		rule.Field(&f.RUC, rule.Digits(11)).Label("RUC"),
		rule.Field(&f.RazonSocial, rule.Required, rule.Max(150)).Label("razón social"),
		rule.Field(&f.NombreComercial, rule.Max(150)),
		rule.Field(&f.Direccion, rule.Required, rule.Max(255)).Label("dirección"),
		rule.Field(&f.Ubigeo, rule.Required, rule.Digits(6),
			rule.When(!conocido, rule.Message(rule.Prohibited, "Elige el distrito de la lista."))),
		// Salen del distrito elegido: solo faltan si no se eligió uno de la lista.
		rule.Field(&f.Departamento, rule.When(!conocido, rule.Required)),
		rule.Field(&f.Provincia, rule.When(!conocido, rule.Required)),
		rule.Field(&f.Distrito, rule.When(!conocido, rule.Required)),
		rule.Field(&f.UsuarioSol, rule.When(nueva, rule.Required), rule.Max(20)).Label("usuario SOL"),
		rule.Field(&f.ClaveSol, rule.When(nueva, rule.Required), rule.Max(50)).Label("clave SOL"),
		rule.Field(&f.Certificado, rule.When(nueva, rule.Required), rule.Max(facturacion.TamanoMaximoKB)),
		rule.Field(&f.Entorno, rule.Required, rule.In("beta", "produccion")),
	), nil
}

// Guardar es un POST (no PUT) porque lleva el archivo del certificado.
func Guardar(r *web.Request) *web.Response {
	form, err := r.Validate[ConfiguracionForm]()
	if err != nil {
		return web.Fail(err)
	}
	empresa, err := empresaDe(r)
	if err != nil {
		return web.Fail(err)
	}
	lugar, _ := facturacion.LugarDe(form.Ubigeo)
	datos := comprobantes.Datos{
		RUC: texto(form.RUC), RazonSocial: form.RazonSocial, Direccion: form.Direccion, Lugar: lugar,
		UsuarioSol: texto(form.UsuarioSol), ClaveSol: texto(form.ClaveSol), Entorno: form.Entorno,
	}
	if nombre, enviado := form.NombreComercial.Get(); enviado {
		datos.NombreComercial, datos.BorrarNombre = nombre, nombre == nil
	}
	if form.Certificado != nil {
		archivo, err := form.Certificado.Open()
		if err != nil {
			return web.Fail(err)
		}
		defer archivo.Close()
		contenido, err := io.ReadAll(archivo)
		if err != nil {
			return web.Fail(err)
		}
		datos.Certificado = string(contenido)
	}

	c, avisos, err := comprobantes.GuardarConfiguracion(r, empresa, datos)
	if err != nil {
		return web.Fail(err)
	}

	return web.JSON(map[string]any{"data": presentar(r, empresa, c), "advertencias": avisos})
}

type serie struct {
	Tipo         string `json:"tipo"`
	Serie        string `json:"serie"`
	UltimoNumero int64  `json:"ultimo_numero"`
	Entorno      string `json:"entorno"`
}

func presentarSerie(s models.Serie) serie {
	return serie{facturacion.ClaveDeTipo[s.TipoDoc], s.Serie, s.UltimoNumero, s.Entorno}
}

func Series(r *web.Request) *web.Response {
	series, err := comprobantes.Series(r, *models.CurrentUser(r).EmpresaID)
	if err != nil {
		return web.Fail(err)
	}
	filas := make([]serie, len(series))
	for i, s := range series {
		filas[i] = presentarSerie(s)
	}

	return respuesta.Data(filas)
}

type SerieForm struct {
	Tipo         string `json:"tipo"`
	Serie        string `json:"serie" transform:"uppercase"`
	UltimoNumero *int64 `json:"ultimo_numero"`
}

func (f *SerieForm) Rules() validation.Rules {
	// Factura empieza con F, boleta con B; las notas, con la de lo que modifican.
	patron := "^[FB][A-Z0-9]{3}$"
	switch f.Tipo {
	case "factura":
		patron = "^F[A-Z0-9]{3}$"
	case "boleta":
		patron = "^B[A-Z0-9]{3}$"
	}

	return validation.For(f,
		rule.Field(&f.Tipo, rule.Required, rule.In("factura", "boleta", "nota_credito", "nota_debito")),
		rule.Field(&f.Serie, rule.Required, rule.Message(rule.Regex(patron),
			"La serie tiene 4 caracteres y empieza con F (facturas) o B (boletas).")),
		rule.Field(&f.UltimoNumero, rule.Required, rule.Min(int64(0)), rule.Max(int64(99999999))),
	)
}

func GuardarSerie(r *web.Request) *web.Response {
	form, err := r.Validate[SerieForm]()
	if err != nil {
		return web.Fail(err)
	}
	s, err := comprobantes.GuardarSerie(r, *models.CurrentUser(r).EmpresaID,
		facturacion.TipoPorClave[form.Tipo], form.Serie, *form.UltimoNumero)
	if err != nil {
		return web.Fail(err)
	}

	return respuesta.Data(presentarSerie(*s))
}

func Ubigeos(*web.Request) *web.Response { return respuesta.Data(facturacion.Ubigeos()) }

// Fechas como las devuelve Laravel en ISO 8601.
func iso(t *time.Time) *string {
	if t == nil {
		return nil
	}
	s := t.In(time.Local).Format("2006-01-02T15:04:05-07:00")

	return &s
}

func texto(v *string) string {
	if v == nil {
		return ""
	}

	return *v
}
