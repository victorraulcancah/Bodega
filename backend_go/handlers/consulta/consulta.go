// Package consulta autocompleta con el DNI o el RUC, sin que la clave salga del
// servidor. Lo encontrado se guarda para no gastar dos consultas.
package consulta

import (
	"context"
	"fmt"
	"log/slog"
	"regexp"
	"strings"
	"time"

	"go.laravel.com/cache"
	"go.laravel.com/httpclient"
	"go.laravel.com/web"

	"app/acceso"
	"app/models"
	"app/plan"
	"app/respuesta"
	"app/services"
)

var (
	esRuc = regexp.MustCompile(`^\d{11}$`)
	esDni = regexp.MustCompile(`^\d{8}$`)
)

// Un RUC puede cambiar de estado; un nombre casi nunca cambia.
var dias = map[string]int{"ruc": 7, "dni": 90}

type Documento struct {
	Tipo            string  `json:"tipo"`
	Numero          string  `json:"numero"`
	Nombre          string  `json:"nombre"`
	NombreComercial *string `json:"nombre_comercial"`
	Direccion       *string `json:"direccion"`
	Estado          *string `json:"estado"`
	Condicion       *string `json:"condicion"`
	Ubigeo          *string `json:"ubigeo"`
	Departamento    *string `json:"departamento"`
	Provincia       *string `json:"provincia"`
	Distrito        *string `json:"distrito"`
}

// Los errores van en el campo "numero": la app y el panel muestran el mensaje.
func fallar(mensaje string) *web.Response { return web.Invalid("numero", mensaje) }

func Show(r *web.Request) *web.Response {
	numero := r.PathValue("numero")
	var tipo string
	switch {
	case esRuc.MatchString(numero):
		tipo = "ruc"
	case esDni.MatchString(numero):
		tipo = "dni"
	default:
		return fallar("Escribe un DNI de 8 dígitos o un RUC de 11.")
	}

	clave := "documento:" + numero
	guardado, hay, err := cache.Get[Documento](r, clave)
	if err != nil {
		return web.Fail(err)
	}
	if hay {
		return respuesta.Data(guardado)
	}

	// Cada consulta nueva gasta de la cuenta del servidor: se descuenta del plan.
	empresa, err := acceso.Empresa(r, models.CurrentUser(r))
	if err != nil {
		return web.Fail(err)
	}
	if empresa != nil {
		tope, err := plan.Tope(r, empresa, "consultas_mes")
		if err != nil {
			return web.Fail(err)
		}
		if tope != "" {
			return fallar(tope)
		}
	}

	documento, aviso := pedir(r, tipo, numero)
	if aviso != "" {
		return fallar(aviso)
	}
	if err := cache.Put(r, clave, documento, time.Duration(dias[tipo])*24*time.Hour); err != nil {
		return web.Fail(err)
	}
	if empresa != nil {
		if err := plan.RegistrarConsulta(r, empresa.ID); err != nil {
			return web.Fail(err)
		}
	}

	return respuesta.Data(documento)
}

// pedir devuelve el documento, o el aviso de por qué no se pudo.
func pedir(ctx context.Context, tipo, numero string) (*Documento, string) {
	config := services.From(ctx).Apisperu
	if config.Token == "" {
		return nil, "La consulta de RUC y DNI no está configurada en el servidor."
	}
	const noDisponible = "La consulta no está disponible ahora. Escribe los datos a mano."

	// La dirección lleva la clave: no se registra.
	res, err := httpclient.Timeout(10*time.Second).AcceptJSON().RedactURL().
		QueryParam("token", config.Token).
		Get(ctx, fmt.Sprintf("%s/%s/%s", config.URL, tipo, numero))
	if err != nil || !res.Successful() {
		estado := 0
		if res != nil {
			estado = res.Status
		}
		slog.WarnContext(ctx, "La consulta de documentos no respondió", "estado", estado)

		return nil, noDisponible
	}
	datos, err := res.JSON[map[string]any]()
	if err != nil {
		datos = map[string]any{}
	}

	// SUNAT deja un guion en lo que no tiene.
	texto := func(campo string) *string {
		if datos[campo] == nil {
			return nil
		}
		valor := strings.TrimSpace(fmt.Sprint(datos[campo]))
		if valor == "" || valor == "-" {
			return nil
		}

		return &valor
	}
	nombre := ""
	if tipo == "ruc" {
		if v := texto("razonSocial"); v != nil {
			nombre = *v
		}
	} else {
		var partes []string
		for _, campo := range []string{"nombres", "apellidoPaterno", "apellidoMaterno"} {
			if v := texto(campo); v != nil {
				partes = append(partes, *v)
			}
		}
		nombre = strings.Join(partes, " ")
	}
	if nombre == "" {
		return nil, "No se encontraron datos de ese número."
	}

	return &Documento{
		Tipo: strings.ToUpper(tipo), Numero: numero, Nombre: nombre,
		NombreComercial: texto("nombreComercial"), Direccion: texto("direccion"), Estado: texto("estado"),
		Condicion: texto("condicion"), Ubigeo: texto("ubigeo"), Departamento: texto("departamento"),
		Provincia: texto("provincia"), Distrito: texto("distrito"),
	}, ""
}
