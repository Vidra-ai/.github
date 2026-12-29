#!/usr/bin/env bash
# Instala la Render CLI con versión y huella fijadas (R11.8, CI-03).
# Para subir de versión se cambian las dos a la vez, con la huella del fichero SHA256SUMS de su release.
set -euo pipefail
VERSION="2.44.0"
SHA256="7c4c81b8a5291176d9cebd5c716bf06dab31e258559eb60abded8844ddd3754d"

carpeta=$(mktemp -d)
trap 'rm -rf "$carpeta"' EXIT
cd "$carpeta"
curl -sSfLo render.zip "https://github.com/render-oss/cli/releases/download/v${VERSION}/cli_${VERSION}_linux_amd64.zip"
echo "${SHA256}  render.zip" | sha256sum -c
unzip -q render.zip "cli_v${VERSION}"
sudo install -m 0755 "cli_v${VERSION}" /usr/local/bin/render
render --version
