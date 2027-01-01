#!/usr/bin/env python3
"""Arma el .env de Go a partir del .env de PHP que ya está en el servidor.

Uso: crear-env.py backend/.env backend_go/.env.example backend_go/.env
No imprime ninguna clave.
"""
import os
import sys
from urllib.parse import quote

DOMINIO = os.environ.get("DOMINIO", "bodega.brintech.tech")

# Pasan tal cual: con APP_KEY están cifrados la clave SOL y el certificado de cada bodega.
IGUALES = [
    "APP_NAME", "APP_KEY", "APP_PREVIOUS_KEYS", "JWT_SECRET", "JWT_TTL", "JWT_REFRESH_TTL",
    "APISPERU_URL", "APISPERU_TOKEN", "SUNAT_URL_BETA", "SUNAT_URL_PRODUCCION",
    "SUPERADMIN_NAME", "SUPERADMIN_EMAIL", "SUPERADMIN_PASSWORD",
    "REVERB_APP_ID", "REVERB_APP_KEY", "REVERB_APP_SECRET",
]


def leer(ruta):
    valores = {}
    with open(ruta, encoding="utf-8") as archivo:
        for linea in archivo:
            linea = linea.strip()
            if linea and not linea.startswith("#") and "=" in linea:
                clave, valor = linea.split("=", 1)
                valores[clave.strip()] = valor.strip()
    return valores


def sin_comillas(valor):
    if len(valor) > 1 and valor[0] == valor[-1] and valor[0] in "\"'":
        return valor[1:-1]
    return valor


def main(php_env, plantilla, salida):
    php = leer(php_env)
    faltan = [c for c in ("APP_KEY", "JWT_SECRET", "DB_DATABASE", "DB_USERNAME") if not php.get(c)]
    if faltan:
        sys.exit(f"En {php_env} falta: {', '.join(faltan)}")

    def db(clave, si_no=""):
        return sin_comillas(php.get(clave, si_no))

    nuevos = {c: php[c] for c in IGUALES if php.get(c)}
    nuevos.update({
        "APP_ENV": "production",
        "APP_DEBUG": "false",
        "APP_URL": f"https://{DOMINIO}",
        "LOG_LEVEL": "warning",
        "DATABASE_URL": '"mysql://{}:{}@{}:{}/{}?loc=America%2FLima&time_zone=%27SYSTEM%27"'.format(
            quote(db("DB_USERNAME"), safe=""), quote(db("DB_PASSWORD"), safe=""),
            db("DB_HOST", "127.0.0.1"), db("DB_PORT", "3306"), db("DB_DATABASE")),
        # Para usar Redis: CACHE_STORE=redis (ver PASAR-A-GO.md).
        "CACHE_PREFIX": "casero_",
        "SERVER_HOST": "127.0.0.1",
        "SERVER_PORT": os.environ.get("PUERTO", "8040"),
        # Los teléfonos entran por nginx con https; Go publica por el mismo camino.
        "BROADCAST_CONNECTION": "reverb" if php.get("REVERB_APP_KEY") else "log",
        "REVERB_HOST": DOMINIO,
        "REVERB_PORT": "443",
        "REVERB_SCHEME": "https",
        "REVERB_SERVER_HOST": "127.0.0.1",
        "REVERB_SERVER_PORT": os.environ.get("PUERTO_VIVO", "8041"),
    })

    lineas, puestos = [], set()
    with open(plantilla, encoding="utf-8") as archivo:
        for linea in archivo.read().splitlines():
            clave = linea.lstrip("# ").split("=", 1)[0].strip()
            if "=" in linea and clave in nuevos and clave not in puestos:
                linea = f"{clave}={nuevos[clave]}"
                puestos.add(clave)
            lineas.append(linea)
    lineas += [f"{c}={v}" for c, v in nuevos.items() if c not in puestos]

    with open(os.open(salida, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o640), "w",
              encoding="utf-8", newline="\n") as archivo:
        archivo.write("\n".join(lineas) + "\n")
    print(f"Creado {salida} con las claves de PHP. Tiempo real: {nuevos['BROADCAST_CONNECTION']}.")


if __name__ == "__main__":
    main(*sys.argv[1:4])
