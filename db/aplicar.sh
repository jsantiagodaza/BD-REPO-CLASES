#!/usr/bin/env bash
# Uso: ./aplicar.sh "postgresql://usuario:clave@host:5432/base" [--sin-semilla] [--pruebas]
# Aplica migraciones en orden, la semilla y (opcional) las pruebas. Se detiene en el primer error.
set -euo pipefail
cd "$(dirname "$0")"
URL="${1:?Falta la URL de conexión}"; shift || true
P="psql $URL -v ON_ERROR_STOP=1 -q"
for f in migrations/*.sql; do echo ">> $f"; $P -f "$f" > /dev/null; done
if [[ " $* " != *" --sin-semilla "* ]]; then echo ">> seed"; $P -f seed/001_datos_semilla.sql > /dev/null; fi
if [[ " $* " == *" --pruebas "* ]]; then
  psql "$URL" -f tests/verificaciones.sql
  psql "$URL" -f tests/pruebas_reglas.sql
fi
