// Package jwt firma y lee las sesiones con el mismo formato que usa hoy
// Laravel (jwt-auth, HS256): con el mismo JWT_SECRET, quien ya inició sesión en
// la app sigue dentro después del cambio.
package jwt

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha1"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"strconv"
	"strings"
	"time"

	"go.laravel.com/cache"
	"go.laravel.com/date"
)

// ErrInvalido es un token mal formado, mal firmado, vencido o anulado.
var ErrInvalido = errors.New("jwt: el token no sirve")

// jwt-auth marca a qué modelo pertenece el token.
var sujeto = func() string {
	suma := sha1.Sum([]byte(`App\Models\User`))

	return hex.EncodeToString(suma[:])
}()

// Datos es lo que va dentro del token.
type Datos struct {
	Usuario  int64
	Emitido  time.Time
	Vence    time.Time
	ID       string
	Recordar bool
}

type carga struct {
	Iss      string      `json:"iss"`
	Iat      int64       `json:"iat"`
	Exp      int64       `json:"exp"`
	Nbf      int64       `json:"nbf"`
	Jti      string      `json:"jti"`
	Sub      json.Number `json:"sub"`
	Prv      string      `json:"prv"`
	Recordar bool        `json:"recordar"`
}

const cabecera = `{"typ":"JWT","alg":"HS256"}`

var base = base64.RawURLEncoding

// Firmador guarda el secreto y los plazos de las sesiones.
type Firmador struct {
	Secreto string
	Emisor  string
	// TTL es lo que dura un token; Renovable, hasta cuándo se puede renovar
	// contando desde que se inició sesión.
	TTL       time.Duration
	Renovable time.Duration
}

func (f Firmador) firma(texto string) (string, error) {
	if f.Secreto == "" {
		return "", errors.New("jwt: falta JWT_SECRET")
	}
	mac := hmac.New(sha256.New, []byte(f.Secreto))
	mac.Write([]byte(texto))

	return base.EncodeToString(mac.Sum(nil)), nil
}

// Emitir crea un token nuevo.
func (f Firmador) Emitir(ctx context.Context, usuario int64, recordar bool) (string, error) {
	ahora := date.Now(ctx)

	return f.firmar(usuario, ahora, ahora.Add(f.TTL), recordar)
}

func (f Firmador) firmar(usuario int64, emitido, vence time.Time, recordar bool) (string, error) {
	aleatorio := make([]byte, 12)
	if _, err := rand.Read(aleatorio); err != nil {
		return "", err
	}
	cuerpo, err := json.Marshal(carga{
		Iss: f.Emisor + "/api/auth/login", Iat: emitido.Unix(), Nbf: emitido.Unix(), Exp: vence.Unix(),
		Jti: base.EncodeToString(aleatorio), Sub: json.Number(strconv.FormatInt(usuario, 10)),
		Prv: sujeto, Recordar: recordar,
	})
	if err != nil {
		return "", err
	}
	texto := base.EncodeToString([]byte(cabecera)) + "." + base.EncodeToString(cuerpo)
	sello, err := f.firma(texto)
	if err != nil {
		return "", err
	}

	return texto + "." + sello, nil
}

// abrir revisa la firma y que no esté anulado; no mira si venció.
func (f Firmador) abrir(ctx context.Context, token string) (Datos, error) {
	partes := strings.Split(token, ".")
	if len(partes) != 3 {
		return Datos{}, ErrInvalido
	}
	cabeza, err := base.DecodeString(partes[0])
	if err != nil {
		return Datos{}, ErrInvalido
	}
	var tipo struct {
		Alg string `json:"alg"`
	}
	if json.Unmarshal(cabeza, &tipo) != nil || tipo.Alg != "HS256" {
		return Datos{}, ErrInvalido
	}
	esperada, err := f.firma(partes[0] + "." + partes[1])
	if err != nil {
		return Datos{}, err
	}
	if !hmac.Equal([]byte(esperada), []byte(partes[2])) {
		return Datos{}, ErrInvalido
	}

	cuerpo, err := base.DecodeString(partes[1])
	if err != nil {
		return Datos{}, ErrInvalido
	}
	var c carga
	if json.Unmarshal(cuerpo, &c) != nil || c.Jti == "" || c.Prv != sujeto {
		return Datos{}, ErrInvalido
	}
	usuario, err := strconv.ParseInt(c.Sub.String(), 10, 64)
	if err != nil {
		return Datos{}, ErrInvalido
	}

	anulado, err := cache.Has(ctx, clave(c.Jti))
	if err != nil {
		return Datos{}, err
	}
	if anulado {
		return Datos{}, ErrInvalido
	}

	return Datos{
		Usuario: usuario, Emitido: time.Unix(c.Iat, 0), Vence: time.Unix(c.Exp, 0),
		ID: c.Jti, Recordar: c.Recordar,
	}, nil
}

// Leer devuelve lo que trae un token vigente.
func (f Firmador) Leer(ctx context.Context, token string) (Datos, error) {
	datos, err := f.abrir(ctx, token)
	if err == nil && !date.Now(ctx).Before(datos.Vence) {
		return Datos{}, ErrInvalido
	}

	return datos, err
}

// Renovar cambia un token, aunque haya vencido, por otro y anula el anterior.
// El plazo para renovar se cuenta desde que se inició sesión.
func (f Firmador) Renovar(ctx context.Context, token string) (string, Datos, error) {
	datos, err := f.abrir(ctx, token)
	if err != nil {
		return "", Datos{}, err
	}
	ahora := date.Now(ctx)
	if !ahora.Before(datos.Emitido.Add(f.Renovable)) {
		return "", Datos{}, ErrInvalido
	}
	if err := f.anular(ctx, datos); err != nil {
		return "", Datos{}, err
	}
	nuevo, err := f.firmar(datos.Usuario, datos.Emitido, ahora.Add(f.TTL), datos.Recordar)

	return nuevo, datos, err
}

// Anular deja sin efecto un token, también uno vencido que aún podría renovarse.
func (f Firmador) Anular(ctx context.Context, token string) error {
	datos, err := f.abrir(ctx, token)
	if errors.Is(err, ErrInvalido) {
		return nil
	}
	if err != nil {
		return err
	}

	return f.anular(ctx, datos)
}

func clave(id string) string { return "jwt:anulado:" + id }

func (f Firmador) anular(ctx context.Context, datos Datos) error {
	queda := datos.Emitido.Add(f.Renovable).Sub(date.Now(ctx))
	if queda <= 0 {
		return nil
	}

	return cache.Put(ctx, clave(datos.ID), true, queda)
}
