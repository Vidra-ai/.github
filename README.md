# .github

Repo especial de la organización — GitHub lo trata distinto por su nombre exacto (`.github`), no por convención nuestra: de aquí heredan automáticamente todos los demás repos de `Vidra-ai` sus plantillas de Issues/PR y las plantillas de workflow que aparecen al crear uno nuevo (pestaña "Actions" → "New workflow"). Solo puede existir uno por organización.

Como todos los repos de la organización, lleva el ruleset «Reglas base» (PR obligatorio en `main`). Aquí conviven dos métodos, ver abajo.

## Método Supabase-Render

Pipeline de los repos del método Supabase-Render (Supabase + FastAPI + React + Render). El
método está en el manual «Cómo crear un proyecto nuevo (Supabase + Render)», y un repo nuevo parte de la plantilla
`Vidra-ai/_plantilla-unidad-despliegue`, que ya trae los workflows llamadores. Las reglas de GitHub (checks
obligatorios, etiquetas solo para admins) son rulesets de organización.

**Este repo es público**: aquí no entra ningún valor de proyecto. Los secretos y variables viven en los entornos
`staging` y `production` de cada repo (su `.github/entornos.yml`).

### Qué hay

| Pieza | Qué hace |
|---|---|
| `.github/workflows/supabase-render-pr.yml` | Jobs `estatico` (gitleaks, reglas de las guías 1 a 11, build de React sin secretos), `pruebas` (Supabase local, pgTAP, advisors, pytest) y `e2e` (Playwright). No toca la nube. |
| `.github/workflows/supabase-render-staging.yml` | Despliega `main` a staging, a mano. |
| `.github/workflows/supabase-render-produccion.yml` | Despliega una etiqueta `X.Y.Z` a producción, a mano, si está en `main` y pasó por staging. |
| `.github/workflows/supabase-render-deriva.yml` | Cada semana, compara las bases con las migraciones y abre una issue si alguien las cambió a mano. |
| `actions/supabase-render/preparar` | corepack, Node con caché de pnpm e instalación de la raíz (CLI de Supabase fijada). |
| `actions/supabase-render/comprobaciones` | gitleaks, `comprobaciones.sh` y `config.py`. |
| `actions/supabase-render/desplegar` | Migraciones, comprobación de la base, variables de Render, servidor, web y humo. La usan staging y producción. |
| `actions/supabase-render/render` | Instala la Render CLI y pone `CORS_ORIGINS` y `VITE_API_URL`. |
| `actions/supabase-render/humo` | Comprueba que lo desplegado responde. |
| `actions/supabase-render/deriva` | `deriva.py` y la issue de aviso. |

### Cómo se usa

Cada repo tiene cuatro llamadores cortos en `.github/workflows/` (`pr.yml`, `staging.yml`, `produccion.yml`,
`deriva.yml`); el ejemplo de cada uno está en la cabecera de su reutilizable. Reglas:

- Se llaman con la etiqueta de la versión, `@supabase-render-v1`. `comprobaciones.sh` acepta esa forma solo para
  `Vidra-ai/.github`; cualquier otra action va fijada por SHA (R11.8).
- El job del llamador de `pr.yml` se llama `comprobar`: los checks salen como `comprobar / estatico`,
  `comprobar / pruebas` y `comprobar / e2e`, que son los que pide el ruleset.
- Los permisos se dan en el job del llamador (el token de la organización es de solo lectura y un reutilizable no
  puede pedir más): `contents: read`; además `actions: read` en producción e `issues: write` en deriva.
- Staging, producción y deriva llevan `secrets: inherit`. Los secretos salen del entorno del repo, que el job del
  reutilizable declara.
- Lo propio de cada proyecto entra por `with:`: `producto`, `rutas-react`, `esquemas-api`, `buckets-publicos`,
  `excepciones-r77`, `variables-web`, `supabase-en-e2e`, `node-version`, `uv-version`, `workflow-staging`, `entornos`.
  Todos tienen un valor por defecto.
- Las pruebas unitarias de la web (`pnpm run test` en `frontend/`) se pasan solas si ese script existe.
- Un proyecto cuyo despliegue no cabe en `desplegar` (crons, variables propias en Render) mantiene sus propios
  `staging.yml` y `produccion.yml` y usa los reutilizables solo para PR y deriva.

### Versiones

- La etiqueta `supabase-render-v1` se mueve con los cambios compatibles. Un cambio que obliga a tocar los llamadores
  (una entrada nueva obligatoria, un check renombrado) saca `supabase-render-v2`.
- Los reutilizables llaman a las acciones por la misma etiqueta. Al sacar una versión nueva se cambian todas a la vez:
  `git grep -l '@supabase-render-v1' -- .github/workflows actions | xargs sed -i 's/@supabase-render-v1/@supabase-render-v2/'`.
- Mover la etiqueta cambia lo que se ejecuta en todos los repos con sus secretos de producción: solo lo hace un admin,
  después de fusionar el PR.

## Qué hay aquí

- **`CONTRIBUTING.md`, `.github/ISSUE_TEMPLATE/`, `.github/issue-branch.yml`** — la metodología de gestión de tareas (Issues, ramas automáticas, el tablero "Vidra — Tareas"). Ver `CONTRIBUTING.md`.
### Método unidad de despliegue (se retira cuando migren los 6 repos)

Lo usan administracion-general, area-general, argenia-general, garmel-general, vidra-general y vidra-simply (llaman a `deploy-production.yml` y `actualizar-paquete.yml`). Se retira cuando migren al método Supabase-Render. Ver la issue #7, «Retirar el método unidad de despliegue».

- **`workflow-templates/`** — plantillas del pipeline estándar de Vidra (ADR-0010 de `vidra-migracion`: Preview/Staging/Production, 3 momentos). Aparecen como tarjetas seleccionables en la pestaña "Actions" de cualquier repo nuevo de la organización:
  - **Vidra — Checks en rama** (momento 1)
  - **Vidra — Checks en main** (momento 2)
  - **Vidra — Suite de tests (esqueleto)** — el TODO a rellenar con los comandos reales de cada proyecto
  - **Vidra — Desplegar a producción** (momento 3) — un archivo casi vacío que solo llama al workflow reutilizable de abajo
  - **Vidra — Actualizar un paquete** — formulario para cambiar la versión de un paquete de Vidra en `unidad.toml` (ADR-0028); llama a `actualizar-paquete.yml`
- **`.github/workflows/deploy-production.yml`** — el workflow reutilizable de verdad (`workflow_call`) para el momento 3: verificar el tag, comprobar que Main Pipeline pasó, disparar los Deploy Hooks de Render. Centralizado aquí porque no cambia nada de un proyecto a otro (a diferencia de los momentos 1 y 2, que sí necesitan referenciar el `test-suite.yml` propio de cada repo — GitHub no permite que un workflow reutilizable alojado aquí referencie un archivo del repo que lo llama, por eso esos dos siguen siendo plantilla-para-copiar, no una referencia en vivo).
- **`.github/workflows/actualizar-paquete.yml`** — reutilizable: cambia `[paquetes]` de `unidad.toml`, ejecuta `unidad sync` con las deploy keys de los paquetes, sube `chore/<paquete>-<version>`, lanza el CI sobre la rama (por eso `ci.yml` acepta `workflow_dispatch`) y deja el enlace para abrir el PR (el org no deja que Actions los abra).
- **`.github/workflows/cleanup-ghcr-untagged.yml`** — limpieza semanal de versiones de paquete sin tag en GHCR (incidente del 20/08/26, ver el propio archivo).

### Usar el pipeline estándar en un repo nuevo (método unidad de despliegue)

1. Actions → New workflow → elegir las 4 tarjetas "Vidra — ...".
2. Rellenar "Vidra — Suite de tests" con los comandos reales (lint/test/build de ese proyecto).
3. Crear el secreto `DEPLOY_HOOK_URLS` (Settings → Secrets and variables → Actions) con las URLs de los Deploy Hooks de Render a disparar, una por línea.
