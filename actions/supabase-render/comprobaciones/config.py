#!/usr/bin/env python3
"""Comprobaciones de supabase/config.jsonc (guías 2, 4, 6 y 8; ADR-0019), método Supabase-Render.

Lo lanza la acción comprobaciones desde la raíz del repo que la llama. Lo propio de cada proyecto llega por
variables de entorno: ESQUEMAS_API y BUCKETS_PUBLICOS, listas separadas por comas.
"""

import json
import os
import pathlib
import sys

def lista(variable: str, defecto: str) -> list[str]:
    return [x.strip() for x in os.environ.get(variable, defecto).split(",") if x.strip()]


ESQUEMAS = lista("ESQUEMAS_API", "public,graphql_public")   # la lista acordada en la guía 6 (R6.4)
BUCKETS_PUBLICOS = set(lista("BUCKETS_PUBLICOS", ""))       # buckets públicos justificados (R6.7)
CLAVES_SECRETAS = {"secret", "pass", "password", "auth_token", "api_key", "client_secret"}


def leer_jsonc(ruta: pathlib.Path) -> dict:
    """Quita los comentarios (// y /* */) y las comas finales, sin tocar el texto de las cadenas."""
    t, salida, i, en_cadena = ruta.read_text(encoding="utf-8"), [], 0, False
    while i < len(t):
        c = t[i]
        if en_cadena:
            salida.append(c)
            if c == "\\":
                salida.append(t[i + 1])
                i += 1
            elif c == '"':
                en_cadena = False
        elif c == '"':
            en_cadena = True
            salida.append(c)
        elif t.startswith("//", i):
            i = t.find("\n", i)
            i = len(t) if i == -1 else i
            continue
        elif t.startswith("/*", i):
            i = t.index("*/", i) + 2
            continue
        elif c in "}]":
            j = len(salida) - 1
            while j >= 0 and salida[j] in " \t\r\n":
                j -= 1
            if j >= 0 and salida[j] == ",":
                del salida[j]
            salida.append(c)
        else:
            salida.append(c)
        i += 1
    return json.loads("".join(salida))


cfg = leer_jsonc(pathlib.Path("supabase/config.jsonc"))
fallos: list[str] = []


def recorrer(nodo: dict, ruta: str = "") -> None:
    for clave, valor in nodo.items():
        if isinstance(valor, dict):
            recorrer(valor, f"{ruta}{clave}.")
        elif clave in CLAVES_SECRETAS and isinstance(valor, str) and valor and not valor.startswith("env("):
            fallos.append(f"R2.3 {ruta}{clave} tiene un valor escrito: usa env(...)")


remotos = cfg.get("remotes", {})
if "inbucket" in cfg or any("inbucket" in r for r in remotos.values()):
    fallos.append("CLI v3: renombra inbucket a local_smtp")
auth = cfg.get("auth", {})
if auth.get("email", {}).get("enable_confirmations") is not True:
    fallos.append("R4.6 auth.email.enable_confirmations debe ser true")
if auth.get("jwt_expiry", 3600) != 3600:
    fallos.append("R4.11 auth.jwt_expiry debe ser 3600")
for entorno in ("staging", "production"):
    a = remotos.get(entorno, {}).get("auth", {})
    if any("*" in u for u in [a.get("site_url", ""), *a.get("additional_redirect_urls", [])]):
        fallos.append(f"R4.7 comodines en remotes.{entorno}.auth")
esquemas = cfg.get("api", {}).get("schemas", [])
if sorted(esquemas) != sorted(ESQUEMAS):
    fallos.append(f"R6.4, R8.9 api.schemas = {esquemas}, no la lista acordada")
for nombre, bucket in cfg.get("storage", {}).get("buckets", {}).items():
    if bucket.get("public") and nombre not in BUCKETS_PUBLICOS:
        fallos.append(f"R6.7 bucket público sin justificar: {nombre}")
funciones = cfg.get("functions", {})
carpeta_funciones = pathlib.Path("supabase/functions")
if carpeta_funciones.is_dir():
    for carpeta in carpeta_funciones.iterdir():
        if carpeta.is_dir() and not carpeta.name.startswith("_"):   # _shared y _tests no son funciones
            if funciones.get(carpeta.name, {}).get("verify_jwt") is not False:
                fallos.append(f"R8.2 falta functions.{carpeta.name} con verify_jwt en false")
recorrer(cfg)

for f in fallos:
    print(f"::error::{f}")
if not fallos:
    print("config.jsonc cumple las reglas")
sys.exit(1 if fallos else 0)
