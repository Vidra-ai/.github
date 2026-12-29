#!/usr/bin/env bash
# Comprueba que lo desplegado responde (guía 11, apartado 11.6), método Supabase-Render. Solo lee, no escribe nada.
# Necesita URL_API, URL_WEB, SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY, las variables del entorno de GitHub.
# PRODUCTO es opcional: solo sale en los mensajes.
set -euo pipefail
: "${URL_API:?}" "${URL_WEB:?}" "${SUPABASE_URL:?}" "${SUPABASE_PUBLISHABLE_KEY:?}"
falla() { echo "::error::$*"; exit 1; }
pide()  { curl -fsS --max-time 30 --retry 5 --retry-all-errors --retry-delay 10 "$@"; }

pide "$URL_API/salud" >/dev/null                        || falla "El servidor no responde en $URL_API/salud"
cabeceras=$(pide -D - -o /dev/null -H "Origin: $URL_WEB" "$URL_API/salud")
[[ "${cabeceras,,}" == *"access-control-allow-origin: $URL_WEB"* ]] \
                                                        || falla "El servidor no acepta a la web: revisa CORS_ORIGINS"
codigo=$(curl -sS --max-time 30 -o /dev/null -w '%{http_code}' "$URL_API/openapi.json")
[[ "$codigo" == 404 ]]                                  || falla "La documentación de la API está a la vista: quita DOCS_API"
pagina=$(pide "$URL_WEB")                               || falla "La web no responde en $URL_WEB"
grep -qF '<div id="root">' <<<"$pagina"                 || falla "La web responde, pero no es la de ${PRODUCTO:-este proyecto}"
pide -H "apikey: $SUPABASE_PUBLISHABLE_KEY" "$SUPABASE_URL/auth/v1/health" >/dev/null \
                                                        || falla "Supabase no responde"
echo "Todo responde: $URL_WEB"
