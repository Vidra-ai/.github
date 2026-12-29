#!/usr/bin/env bash
# Checks estáticos de las guías 1 a 11 (guía 11, apartado 11.4), método Supabase-Render.
# Lo lanza la acción comprobaciones desde la raíz del repo que la llama. Cada fallo cita su regla. Los bloques de frontend/, backend/, e2e/ y supabase/functions/
# solo se comprueban cuando esa parte existe, y los del cliente de Supabase, cuando el código lo usa.
set -uo pipefail
BASE="origin/${GITHUB_BASE_REF:-main}"
RUTAS_REACT="${RUTAS_REACT:-frontend/src/rutas}"   # donde el proyecto define sus rutas (CLAUDE.md)
EXCEPCIONES_R77="${EXCEPCIONES_R77:-scripts/ci/excepciones-r7.7.txt}"  # conexiones directas anotadas (R7.7)
[ -f "$EXCEPCIONES_R77" ] || EXCEPCIONES_R77=/dev/null
fallos=0
falla()   { echo "::error::$*"; fallos=$((fallos + 1)); }
hay()     { git grep -qE "$@"; }                    # hay <regex> -- <rutas>
nuevos()  { git diff --name-only --diff-filter=A "$BASE"...HEAD -- "$@"; }
tocados() { git diff --name-only "$BASE"...HEAD -- "$@"; }

# Guías 1, 2 y 6: claves, ficheros que no se versionan y versiones fijadas
hay 'sb_secret_[A-Za-z0-9]' -- . ':!*.md'          && falla "R1.10 clave secreta en el repositorio"
hay 'service_role' -- frontend backend ':!*.md'    && falla "R1.9 uso de la clave heredada service_role"
hay 'VITE_[A-Z_]*SECRET' -- .                      && falla "R1.10 variable VITE_ con un secreto"
hay 'sb_publishable_[A-Za-z0-9]' -- frontend/src   && falla "R6.6 clave publicable escrita en el código"
git grep -nE 'postgres(ql)?://[^:@/ ]+:[^@/ ]+@' -- . ':!*.md' | grep -v '@127\.0\.0\.1' \
                                                   && falla "R6.6 contraseña en una cadena de conexión"
git ls-files supabase/functions/.env supabase/signing_keys.json e2e/playwright/.auth \
  e2e/test-results e2e/playwright-report | grep -c . >/dev/null && falla "R4.2, R8.5, R10.5 fichero que no se versiona"
jq -e '.devDependencies.supabase | test("^[0-9]+\\.[0-9]+\\.[0-9]+$")' package.json >/dev/null \
                                                   || falla "R2.1 Supabase CLI sin versión exacta"
if [ -f e2e/package.json ]; then
  jq -e '.devDependencies["@playwright/test"] | test("^[0-9]+\\.[0-9]+\\.[0-9]+$")' e2e/package.json >/dev/null \
                                                   || falla "R10.1 Playwright sin versión exacta"
fi

# Guías 3 y 5: migraciones
[ -n "$(git diff --name-only --diff-filter=MDR "$BASE"...HEAD -- supabase/migrations)" ] \
                                                   && falla "R3.6 se modifica, renombra o borra una migración de main"
for f in $(nuevos 'supabase/migrations/*.sql'); do
  if grep -qiE '^\s*create table' "$f"; then
    grep -qi 'enable row level security' "$f"   || falla "R3.5 $f crea una tabla sin RLS"
    grep -qiE '^\s*grant ' "$f"                  || falla "R3.5 $f crea una tabla sin GRANT"
  fi
  grep -qi 'grant all on all tables' "$f"        && falla "R5.1 $f usa grant all on all tables"
  grep -qi 'security definer' "$f" && grep -iE 'create (or replace )?function' "$f" | grep -vic 'function private\.' >/dev/null \
                                                 && falla "R5.8 $f: security definer fuera del esquema private"
  grep -qi 'create index concurrently' "$f"      && falla "Guía 3: $f usa concurrently, que falla en las ramas de preview"
done

# Guías 5, 9 y 10: lo nuevo llega con su prueba
if nuevos 'supabase/migrations/*.sql' | xargs -r grep -liE 'create (table|policy|(or replace )?function)' | grep -c . >/dev/null; then
  [ -n "$(tocados supabase/tests)" ]             || falla "R5.12, R9.12 tablas, políticas o funciones nuevas sin cambios en supabase/tests"
fi
for d in $(nuevos 'supabase/functions/*/index.ts' | xargs -r -n1 dirname | xargs -r -n1 basename); do
  [[ $d == _* ]] && continue
  [ -d "supabase/functions/_tests/$d" ]          || falla "R9.7 la función $d no tiene carpeta en supabase/functions/_tests"
done
[ -n "$(nuevos backend/app/rutas)" ] && [ -z "$(tocados backend/tests)" ] && falla "R9.8 rutas nuevas de FastAPI sin pruebas"
[ -n "$(nuevos "$RUTAS_REACT")" ] && [ -z "$(tocados e2e/pruebas)" ]     && falla "R10.9 pantalla nueva de React sin su E2E"
hay 'test db.*(--remote|--linked|--db-url)' -- . ':!*.md' && falla "R9.10 test db contra la nube"
hay 'supabase\.co' -- backend/tests supabase/functions/_tests          && falla "R9.10 URL de la nube en las pruebas"
hay 'no_plan|dbdev|ASGITransport' -- supabase/tests backend/tests supabase/functions/_tests \
                                                                         && falla "R9.1, R9.8, R9.11"

# Guía 4: autenticación
hay 'SUPABASE_JWT_SECRET|jwt_secret|verify_signature' -- backend ':!*.md' && falla "R4.2, R4.3 secreto JWT o firma sin verificar"
if [ -d frontend/src ]; then
  [ "$(git grep -c 'createClient(' -- frontend/src | awk -F: '{s+=$NF} END {print s+0}')" -le 1 ] \
                                                                         || falla "R4.4 más de un createClient en React"
  if hay 'createClient' -- frontend/src; then
    hay "flowType: 'pkce'" -- frontend/src                               || falla "R4.4 falta flowType: 'pkce'"
  fi
fi

# Guía 7: código cliente
git grep -n 'createClient(' -- frontend/src | grep -v 'createClient<Database>' && falla "R7.1 createClient sin <Database>"
hay 'supabase\.from\(' -- frontend/src ':!frontend/src/api'            && falla "R7.11 consultas fuera de frontend/src/api"
git grep -l 'new QueryClient(' -- frontend/src | xargs -r grep -L 'retry' | grep -c . >/dev/null \
                                                                         && falla "R7.11 QueryClient sin retry"
hay 'acreate_client\(' -- backend/app ':!backend/app/auth.py' ':!backend/app/db/cliente.py' ':!backend/app/db/sistema.py' \
                                                                         && falla "R7.4 cliente de supabase-py fuera de su sitio"
if hay '^(from|import) supabase|supabase-py|acreate_client' -- backend/app backend/pyproject.toml; then  # solo si hay cliente supabase-py (ADR-0024: hoy no)
  grep -q 'httpx_client' backend/app/db/cliente.py 2>/dev/null          || falla "R7.4 cliente.py sin httpx_client"
fi
hay 'db\.sistema|db import sistema' -- backend/app ':!backend/app/main.py' ':!backend/app/tareas' ':!backend/app/db/sistema.py' \
                                                                         && falla "R7.6 módulo de sistema fuera de main.py y tareas/"
git grep -lE '\b(asyncpg|psycopg|sqlalchemy)\b' -- backend ':!*.md' | grep -vxFf "$EXCEPCIONES_R77" \
                                                                         && falla "R7.7 conexión directa sin excepción anotada"

# Guía 8: Edge Functions
hay "(npm|jsr):(@[^/'\"]+/)?[^@'\"]+['\"]|(npm|jsr):[^'\"]+@[0-9]+['\"]" -- supabase/functions \
                                                                         && falla "R8.2 importación sin versión exacta"
git grep -l 'Deno.serve(' -- supabase/functions | xargs -r grep -L 'withSupabase' | grep -c . >/dev/null \
                                                                         && falla "R8.3 Deno.serve sin withSupabase"
hay "auth: 'secret'" -- supabase/functions                               && falla "R8.3 auth: 'secret' sin nombre de clave"
hay 'SERVICE_ROLE_KEY|SECRET_KEYS' -- supabase/functions                 && falla "R8.5 lectura manual de claves"
hay 'console\.' -- supabase/functions ':!supabase/functions/_shared/log.ts' ':!supabase/functions/_tests' \
                                                                         && falla "R8.12 console. fuera de _shared/log.ts"
hay '(cron\.schedule|net\.http_post).*(sb_secret_|https://[a-z0-9]{20}\.supabase\.co)' -- supabase/migrations \
                                                                         && falla "R6.6, R8.6, R8.7 clave o URL escrita en una tarea"

# Guía 10: E2E e integración
hay 'waitForTimeout|xpath=|describe\.serial|email_confirmed_at|auth\.admin' -- e2e ':!*.md' && falla "R10.6 a R10.8"
hay "locator\('\." -- e2e                                                 && falla "R10.7 selector CSS de clase"
hay '(page|context)\.route\(.*/(rest|auth|storage|realtime)/v1' -- e2e    && falla "R10.3 se simula Supabase"
hay 'supabase\.co' -- e2e ':!e2e/playwright.humo.config.ts' ':!*.md'     && falla "R10.2 URL de la nube en e2e"
hay 'retries:\s*[1-9]' -- e2e/playwright.config.ts                       && falla "R10.7 retries distinto de 0"
hay 'dependency_overrides' -- backend/tests/integracion                  && falla "R10.10"

# Guía 11: workflows
hay 'functions deploy|db push|config push|secrets set|seed buckets' -- .github ':!.github/workflows/staging.yml' ':!.github/workflows/produccion.yml' \
                                                                         && falla "R8.12, R11.4 despliegue fuera de staging.yml y produccion.yml"
hay -- '--remote' -- .github/workflows/pr.yml                             && falla "R11.3 el workflow del PR toca un proyecto en la nube"
hay 'pull_request_target|continue-on-error' -- .github/workflows         && falla "R11.3, R11.12"
# Los reutilizables y acciones de Vidra-ai/.github van por su etiqueta de versión (supabase-render-vN).
git grep -hE '^\s*(- )?uses: ' -- .github/workflows | grep -vE '@[0-9a-f]{40}' \
  | grep -vE 'uses: Vidra-ai/\.github/[^@ ]+@supabase-render-v[0-9]+\s*(#.*)?$' | grep -c . >/dev/null \
                                                                         && falla "R11.8 action sin fijar por SHA"

[ "$fallos" -eq 0 ] || { echo "$fallos comprobaciones fallidas"; exit 1; }
echo "Comprobaciones superadas"
