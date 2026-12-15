#!/usr/bin/env bash
# Destruye el entorno seleccionado, incluido el volumen y sus datos.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  printf 'Uso: bash infra/scripts/down.sh [dev|prod]\n'
  printf 'Por defecto usa dev. Destruye el entorno y TODOS sus datos; solicita confirmación.\n'
  exit 0
fi

[[ $# -le 1 ]] || die "Uso: bash infra/scripts/down.sh [dev|prod]"
ENVIRONMENT="${1-dev}"
require_env "$ENVIRONMENT"
warn "Se destruirá $ENVIRONMENT, incluido su volumen y TODOS sus datos."
exec bash "$SCRIPTS_DIR/destroy.sh" "$ENVIRONMENT"
