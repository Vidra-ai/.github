#!/usr/bin/env bash
# Escribe en Render las variables de cada servicio (ADR-0018). Van antes de desplegar,
# porque el servidor las lee al arrancar y la web al construirse.
# El valor sale del entorno de GitHub; a mano, en Render, no se cambia ninguna.
set -euo pipefail
: "${RENDER_API_KEY:?}" "${RENDER_ID_SERVIDOR:?}" "${RENDER_ID_WEB:?}" "${URL_API:?}" "${URL_WEB:?}"

pone() { # servicio, variable, valor
  jq -n --arg valor "$3" '{value: $valor}' \
    | curl -fsS --max-time 30 --retry 3 -o /dev/null -X PUT "https://api.render.com/v1/services/$1/env-vars/$2" \
        -H "Authorization: Bearer $RENDER_API_KEY" -H "Content-Type: application/json" --data-binary @- \
    || { echo "::error::No se ha podido escribir $2 en Render. Si es un 403, a RENDER_API_KEY le falta el permiso de escribir variables"; exit 1; }
  echo "$2 puesta"
}

pone "$RENDER_ID_SERVIDOR" CORS_ORIGINS "$URL_WEB" # qué web puede llamar al servidor
pone "$RENDER_ID_WEB" VITE_API_URL "$URL_API"      # a qué servidor llama la web
