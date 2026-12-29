"""Comprueba si la base tiene cambios que no salen del repo (guía 11, apartado 11.8). Solo lee.

Una migración fusionada y todavía sin desplegar no es deriva: como se despliega a mano (ADR-0021), se aparta
mientras se compara. Sí lo son un cambio hecho a mano y una migración aplicada que no está en el repo.

Lo lanza la acción deriva del método Supabase-Render, desde la raíz del repo que la llama.
Uso, desde la raíz de ese repo (con la ruta a este fichero):
    python3 deriva.py --remote  # el proyecto enlazado; solo lo usa la acción
    python3 deriva.py           # la base local, para probarlo
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

MIGRACIONES = Path("supabase/migrations")


def supabase(*args: str) -> dict:
    orden = [shutil.which("pnpm") or "pnpm", "exec", "supabase", *args, *sys.argv[1:], "--output-format", "json"]
    return json.loads(subprocess.run(orden, stdout=subprocess.PIPE, encoding="utf-8", check=True).stdout)


def comparar_sin(pendientes: list[str]) -> str:
    """Devuelve el SQL que separa la base de las migraciones, sin contar las pendientes."""
    with tempfile.TemporaryDirectory() as aparte:
        ficheros = [f for version in pendientes for f in MIGRACIONES.glob(f"{version}_*.sql")]
        for fichero in ficheros:
            shutil.move(fichero, aparte)
        try:
            return supabase("db", "diff")["diff"]
        finally:
            for fichero in ficheros:
                shutil.move(Path(aparte) / fichero.name, fichero)


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")  # sin esto, Windows muestra mal los acentos
    historial = supabase("migration", "list")["migrations"]
    pendientes = [m["local"] for m in historial if not m["remote"]]
    desconocidas = [m["remote"] for m in historial if not m["local"]]
    diferencias = comparar_sin(pendientes)

    if pendientes:
        print(f"Pendientes de desplegar, no es deriva: {', '.join(pendientes)}")
    if desconocidas:
        print(f"::error::Migraciones aplicadas que no están en el repo: {', '.join(desconocidas)}")
    if diferencias:
        print(diferencias)
        print("::error::La base tiene cambios que no están en las migraciones del repo")
    if not (desconocidas or diferencias):
        print("La base coincide con el repo")
        return 0

    if salida := os.environ.get("GITHUB_OUTPUT"):
        with open(salida, "a", encoding="utf-8") as f:
            f.write("deriva=si\n")  # distingue la deriva de un fallo de conexión: solo la primera abre una issue
    return 1


if __name__ == "__main__":
    sys.exit(main())
