#!/bin/sh
# Public mobile configuration is injected at compile time, never sourced as shell code.
set -eu
project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$project_dir"
if [ ! -f .env ]; then
  echo 'Falta .env. Copia .env.example a .env y configura API_BASE_URL.' >&2
  exit 1
fi
case "${1:-}" in
  run|build|test) ;;
  *) echo 'Uso: ./tool/flutter_env.sh run|build|test [opciones de Flutter]' >&2; exit 1 ;;
esac
exec flutter "$@" --dart-define-from-file="$project_dir/.env"
